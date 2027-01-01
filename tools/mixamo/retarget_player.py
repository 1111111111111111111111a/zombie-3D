#!/usr/bin/env python3
"""主角走/跑 Mixamo 离线重定向 → assets/mixamo/player_motion.json

做法与丧尸（zombie_motion.json）同一套：保留主角分件刚性模型，只把 Mixamo 骨架片段
离线采样成每帧关节角曲线，运行期在 humanoid.gd 里按走/跑权重叠到现有程序步态上。

源片段（tools/mixamo/，来自公开 Mixamo 资产导出 GLB，24fps、带原地根位移）：
  Walk.glb         1.00s 一个完整步态循环（两步），根位移 1.69m
  Standard_Run.glb 0.708s 一个完整冲刺循环（两步），根位移 3.13m
  Slow_Run.glb     0.708s 一个慢跑循环（备选），根位移 2.21m

每帧 21 个数（与 zombie_motion.json 同布局）：
  [0] root_y      髋高（按主角腿长 0.907 缩放，0 = 直腿站立脚踩地）
  [1..3] torso    lean(前倾+, 前倾为负) / twist / roll —— 脊柱上段相对静止姿态（角色朝向空间）
  [4..6] head     相对躯干 pitch/yaw/roll
  [7..9] arm_l    上臂 pitch / 外展 / 前臂屈
  [10..12] arm_r
  [13..16] leg_l  大腿 pitch / 外展 / 小腿(负=屈膝) / 踝屈伸(正=勾脚尖)
  [17..20] leg_r
"""
import json, math, os, sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from glb_sample import Anim  # noqa: E402

BN = ['Hips', 'Spine', 'Spine1', 'Spine2', 'Neck', 'Head',
      'LeftArm', 'LeftForeArm', 'LeftHand', 'RightArm', 'RightForeArm', 'RightHand',
      'LeftUpLeg', 'LeftLeg', 'LeftFoot', 'LeftToeBase',
      'RightUpLeg', 'RightLeg', 'RightFoot', 'RightToeBase']
S = [-1.0, 1.0, -1.0]          # Mixamo(+X左,+Y上,+Z前) → Godot(+X右,+Y上,-Z前)
OUR_LEG = 0.907                # 主角 髋关节(0.90) → 脚底：0.405*(0.40+...) 见 humanoid.gd drop 公式 + 0.102
MIX_HIP_REST = 1.043           # Mixamo T-pose Hips 高度（脚底 y=0）
K = OUR_LEG / MIX_HIP_REST


def cj(R):
    return [[S[i] * R[i][j] * S[j] for j in range(3)] for i in range(3)]


def mm(A, B):
    return [[sum(A[i][k] * B[k][j] for k in range(3)) for j in range(3)] for i in range(3)]


def tr(R):
    return [[R[j][i] for j in range(3)] for i in range(3)]


def sub(a, b):
    return [a[i] - b[i] for i in range(3)]


def vc(v):
    return [S[i] * v[i] for i in range(3)]


def norm(v):
    l = math.sqrt(sum(x * x for x in v)) or 1.0
    return [x / l for x in v]


def euler_yxz(R):
    x = math.asin(max(-1.0, min(1.0, -R[1][2])))
    y = math.atan2(R[0][2], R[2][2])
    z = math.atan2(R[1][0], R[1][1])
    return x, y, z


def pitch(d):   # 下垂方向(0,-1,0)=0，向前(-Z)为正
    return math.atan2(-d[2], -d[1])


def abduct(d):
    return math.asin(max(-1.0, min(1.0, d[0])))


def rest_basis(anim):
    cache = {}

    def loc(i):
        n = anim.nodes[i]
        from glb_sample import quat_to_mat
        m = quat_to_mat(n.get('rotation', [0, 0, 0, 1]))
        return m, list(n.get('translation', [0, 0, 0]))

    def w(i):
        if i in cache:
            return cache[i]
        m, t = loc(i)
        if i in anim.parent:
            pm, pp = w(anim.parent[i])
            col = [sum(pm[r][c] * t[c] for c in range(3)) for r in range(3)]
            res = (mm(pm, m), [pp[k] + col[k] for k in range(3)])
        else:
            res = (m, t)
        cache[i] = res
        return res

    out = {}
    for nm in BN:
        i = anim.name_to_idx['mixamorig:' + nm]
        out[nm] = w(i)
    return out


def toe_dir(sk):
    return norm(vc(sub(sk['LeftToeBase'][1], sk['LeftFoot'][1])))


def frame_vec(anim, rest, t):
    sk = anim.skeleton_at(t, BN)
    rs = rest
    # root_y：脚底踩地反解
    root_y = K * sk['Hips'][1][1] - 0.90
    # torso：spine2 相对静止姿态（角色朝向空间，含骨盆摆动）
    Rs_rest = cj(rs['Spine2'][0])
    Rs = cj(sk['Spine2'][0])
    Rrel = mm(Rs, tr(Rs_rest))
    tlean, ttwist, troll = euler_yxz(Rrel)
    # head：相对躯干
    Rh = mm(cj(sk['Head'][0]), tr(cj(rs['Head'][0])))
    Rh_rel = mm(tr(Rrel), Rh)
    hx, hy, hz = euler_yxz(Rh_rel)
    out = [root_y, tlean, ttwist, troll, hx, hy, hz]
    # arms
    for side in ('Left', 'Right'):
        d1 = norm(vc(sub(sk[side + 'ForeArm'][1], sk[side + 'Arm'][1])))
        d2 = norm(vc(sub(sk[side + 'Hand'][1], sk[side + 'ForeArm'][1])))
        out += [pitch(d1), abduct(d1), pitch(d2) - pitch(d1)]
    # legs
    for side in ('Left', 'Right'):
        d1 = norm(vc(sub(sk[side + 'Leg'][1], sk[side + 'UpLeg'][1])))
        d2 = norm(vc(sub(sk[side + 'Foot'][1], sk[side + 'Leg'][1])))
        # 踝关节屈伸：脚骨相对小腿骨的局部旋转（相对静止姿态）的 X 角，正=勾脚尖、负=绷脚背
        rel = mm(tr(cj(sk[side + 'Leg'][0])), cj(sk[side + 'Foot'][0]))
        rel0 = mm(tr(cj(rs[side + 'Leg'][0])), cj(rs[side + 'Foot'][0]))
        ax = euler_yxz(mm(rel, tr(rel0)))[0]
        out += [pitch(d1), abduct(d1), pitch(d2) - pitch(d1), ax]
    return out


def retarget(path):
    anim = Anim(path)
    rest = rest_basis(anim)
    ts = anim.times
    fps = round(1.0 / (ts[1] - ts[0]))
    n = len(ts)
    rows = [[round(x, 4) for x in frame_vec(anim, rest, ts[i])] for i in range(n)]
    # 首尾是否已闭环（Walk 末帧=首帧）；否则整段做均匀缝补，把首尾差摊到一个周期里
    gap = max(abs(a - b) for a, b in zip(rows[0], rows[-1]))
    if gap < 0.03:
        rows = rows[:-1]
        period = (n - 1) / fps
    else:
        N = len(rows)
        # 缝补：以首帧为基准，把「末帧→首帧」的跳变均匀摊回整个周期，保证首尾连续不顿
        d = [rows[-1][c] - rows[0][c] for c in range(len(rows[0]))]
        for i in range(N):
            k = i / float(N)
            rows[i] = [round(rows[i][c] - d[c] * k, 4) for c in range(len(rows[i]))]
        period = n / fps
    out = list(rows) + [list(rows[0])]
    return {'dur': round(period, 4), 'fps': fps, 'frames': len(rows), 'data': out}


def main():
    src = sys.argv[1] if len(sys.argv) > 1 else 'all'
    out_path = os.path.join(HERE, '..', '..', 'assets', 'mixamo', 'player_motion.json')
    clips = {}
    specs = [('walk', 'Walk.glb', 1.69), ('run', 'Standard_Run.glb', 3.13), ('jog', 'Slow_Run.glb', 2.21)]
    for name, fn, loop_m in specs:
        if src != 'all' and src != name:
            continue
        c = retarget(os.path.join(HERE, fn))
        c['loop_m'] = loop_m
        c['src'] = fn
        clips[name] = c
    if os.path.exists(out_path) and src != 'all':
        old = json.load(open(out_path))
        old.update(clips)
        clips = old
    with open(out_path, 'w') as f:
        json.dump(clips, f)
    for name, c in clips.items():
        print(name, c.get('src', ''), 'dur', c['dur'], 'fps', c['fps'], 'frames', c['frames'], 'rows', len(c['data']), 'loop_m', c['loop_m'])
    print('wrote', out_path)


if __name__ == '__main__':
    main()
