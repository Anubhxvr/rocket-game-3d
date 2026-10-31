"""Offline comparison fixture from the inspected MIT poliastro Vallado implementation.
No pip packages required. The runtime game does not import this reference.
"""
import ast
import json
import math
from pathlib import Path
from types import SimpleNamespace

project = Path(__file__).resolve().parents[1]
source = project / 'docs/references/poliastro-vallado.py.txt'
module = ast.parse(source.read_text())
function = next(n for n in module.body if isinstance(n, ast.FunctionDef) and n.name == 'vallado')
function.decorator_list = []

class Vector(list):
    def __matmul__(self, other):
        return sum(a * b for a, b in zip(self, other))

def c2(z):
    if abs(z) < 1e-6:
        return 0.5 - z / 24 + z*z / 720 - z**3 / 40320
    return (1 - math.cos(math.sqrt(z))) / z if z > 0 else (math.cosh(math.sqrt(-z)) - 1) / -z

def c3(z):
    if abs(z) < 1e-6:
        return 1/6 - z / 120 + z*z / 5040 - z**3 / 362880
    root = math.sqrt(abs(z))
    return (root - math.sin(root)) / root**3 if z > 0 else (math.sinh(root) - root) / root**3

namespace = {'np': SimpleNamespace(sign=lambda x: 1 if x >= 0 else -1, sqrt=math.sqrt, log=math.log),
             'norm': lambda v: math.sqrt(v @ v), 'c2': c2, 'c3': c3}
exec(compile(ast.Module(body=[function], type_ignores=[]), str(source), 'exec'), namespace)
mu = 3.986004418e14
r = 6571000.0
speed = math.sqrt(mu / r)
cases = []
for ratio in [0.8, 1.0, 1.2, 1.7]:
    for dt in [30.0, 900.0, 20000.0]:
        pos = Vector([r, 0, 0])
        vel = Vector([100, speed * ratio, 500])
        f, g, fd, gd = namespace['vallado'](mu, pos, vel, dt, 500)
        cases.append({'mu': mu, 'position': pos, 'velocity': vel, 'dt': dt,
                      'expected_position': [f*a + g*b for a, b in zip(pos, vel)],
                      'expected_velocity': [fd*a + gd*b for a, b in zip(pos, vel)]})
output = project / 'docs/validation/poliastro-orbit-reference.json'
output.write_text(json.dumps({'source_blob': '6ac61be9355edeede2ebd30a9c2b21eb0153a457', 'cases': cases}, indent=2))
print(f'Generated {len(cases)} inspected-source reference cases: {output.name}')
