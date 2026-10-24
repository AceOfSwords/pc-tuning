"""Fit a simple physical model to the clock-cap sweep and find the FPS-per-watt optimum."""
import csv, sys

rows = list(csv.DictReader(open(sys.argv[1])))
f = [float(r['Clock']) for r in rows]
V = [float(r['V']) for r in rows]
P = [float(r['W']) for r in rows]
F = [float(r['FPS']) for r in rows]

def lstsq(X, y):
    # normal equations, small dense solve
    n = len(X[0])
    A = [[sum(x[i] * x[j] for x in X) for j in range(n)] for i in range(n)]
    b = [sum(x[i] * yy for x, yy in zip(X, y)) for i in range(n)]
    for i in range(n):
        p = max(range(i, n), key=lambda r: abs(A[r][i])); A[i], A[p] = A[p], A[i]; b[i], b[p] = b[p], b[i]
        for r in range(n):
            if r != i:
                m = A[r][i] / A[i][i]
                A[r] = [a - m * c for a, c in zip(A[r], A[i])]; b[r] -= m * b[i]
    return [b[i] / A[i][i] for i in range(n)]

# Voltage: floor = mean of the floored points; above the knee a quadratic through the upper points
floor_pts = [v for v in V if v < 0.83]
vfloor = sum(floor_pts) / len(floor_pts)
upper = [(fi, vi) for fi, vi in zip(f, V) if vi >= 0.83 or fi > 2000]
qa, qb, qc = lstsq([[1, x, x * x] for x, _ in upper], [v for _, v in upper])
def volt(x):
    return max(vfloor, qa + qb * x + qc * x * x)
# knee: where the quadratic meets the floor
knee = next(x for x in range(1400, 2700) if qa + qb * x + qc * x * x >= vfloor)

# Power: P = P0 + k * f * V^2
P0, k = lstsq([[1, fi * volt(fi) ** 2] for fi in f], P)
def power(x): return P0 + k * x * volt(x) ** 2

# FPS: linear in clock
fa, fb = lstsq([[1, fi] for fi in f], F)
def fps(x): return fa + fb * x

print(f"Voltage floor {vfloor:.3f} V, knee at ~{knee} MHz")
print(f"Power model: P = {P0:.1f} W fixed + {k*1e6:.2f}e-6 * f * V^2")
print(f"FPS model:   FPS = {fa:.2f} + {fb*1000:.3f} per 1000 MHz")
print("\nFit check (measured vs model):")
for fi, pi, Fi in zip(f, P, F):
    print(f"  {fi:6.0f} MHz: power {pi:6.1f} vs {power(fi):6.1f} W | FPS {Fi:5.1f} vs {fps(fi):5.1f}")

clocks = range(1400, 2421)
eff = {x: fps(x) / power(x) for x in clocks}
best = max(eff, key=eff.get)
ref = eff[2399]
print(f"\nPeak efficiency at {best} MHz actual clock (cap ~{best + 80} MHz): "
      f"{fps(best):.1f} FPS @ {power(best):.0f} W, {100 * eff[best] / ref:.0f}% of uncapped FPS/W")

# Range within 1% / 3% of peak efficiency
for tol in (0.01, 0.03):
    ok = [x for x in clocks if eff[x] >= eff[best] * (1 - tol)]
    print(f"Within {int(tol*100)}% of peak efficiency: {min(ok)}-{max(ok)} MHz actual")

print("\nActual MHz | cap~ | V     | Power W | FPS  | FPS% | Power% | FPS/W% | W per extra FPS (marginal)")
for x in list(range(1500, 2401, 100)) + [best]:
    marg = (power(x + 10) - power(x - 10)) / (fps(x + 10) - fps(x - 10))
    print(f"  {x:5d}    | {x+80:4d} | {volt(x):.3f} | {power(x):6.1f}  | {fps(x):4.1f} | {100*fps(x)/fps(2399):4.0f} | "
          f"{100*power(x)/power(2399):5.0f}  | {100*eff[x]/ref:5.0f}  | {marg:5.1f}")
