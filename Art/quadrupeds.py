"""Implicit anatomy, in metres in the quadruped's bind space. Exports watertight meshes and rigs."""
import numpy as np, trimesh, sys
from scipy import sparse
from scipy.ndimage import map_coordinates
from skimage.measure import marching_cubes
from common import export, export_rig, smooth, mix

# Canonical 28-bone quadruped skeleton indices
B_PELVIS = 0
B_LUMBAR = 1
B_THORAX = 2
B_NECK_LO = 3
B_NECK_HI = 4
B_HEAD = 5
B_EAR_L = 6
B_EAR_R = 7
B_SCAP_L = 8
B_HUM_L = 9
B_RAD_L = 10
B_FPAW_L = 11
B_SCAP_R = 12
B_HUM_R = 13
B_RAD_R = 14
B_FPAW_R = 15
B_FEM_L = 16
B_TIB_L = 17
B_META_L = 18
B_HPAW_L = 19
B_FEM_R = 20
B_TIB_R = 21
B_META_R = 22
B_HPAW_R = 23
B_TAIL0 = 24
B_TAIL1 = 25
B_TAIL2 = 26
B_TAIL3 = 27
BONE_COUNT = 28

LEFT_LIMB_BONES = [B_SCAP_L, B_HUM_L, B_RAD_L, B_FPAW_L, B_FEM_L, B_TIB_L, B_META_L, B_HPAW_L]
RIGHT_LIMB_BONES = [B_SCAP_R, B_HUM_R, B_RAD_R, B_FPAW_R, B_FEM_R, B_TIB_R, B_META_R, B_HPAW_R]
SPINE_BONES = [B_PELVIS, B_LUMBAR, B_THORAX, B_NECK_LO, B_NECK_HI, B_HEAD]


def _bone_sigmas():
    s = np.full(BONE_COUNT, 0.024, dtype=np.float32)
    for b in [B_PELVIS, B_LUMBAR, B_THORAX, B_NECK_LO, B_NECK_HI]:
        s[b] = 0.036
    s[B_HEAD] = 0.026
    s[B_EAR_L] = s[B_EAR_R] = 0.018
    for b in [B_SCAP_L, B_SCAP_R, B_HUM_L, B_HUM_R, B_FEM_L, B_FEM_R]:
        s[b] = 0.025
    for b in [B_RAD_L, B_RAD_R, B_FPAW_L, B_FPAW_R,
              B_TIB_L, B_TIB_R, B_META_L, B_META_R, B_HPAW_L, B_HPAW_R]:
        s[b] = 0.017
    s[B_TAIL0] = 0.024
    return s


def build_skeleton(kind):
    """Returns list of (name, parent, head_xyz, tail_xyz, radius) for BONE_COUNT bones."""
    if kind == 'dog':
        # Shiba Inu anatomical landmarks in dog bind space (adult scale = 0.72).
        # Head origin matches CompanionFace / CompanionSkull / Scene.msl groom().
        head = np.array([0.0, 0.599, 0.352])
        def side_pair(sign):
            s = float(sign)
            return dict(
                ear=(head + [s * 0.068, 0.073, -0.010], head + [s * 0.096, 0.184, -0.022], 0.022),
                scap=([s * 0.070, 0.518, 0.145], [s * 0.085, 0.402, 0.212], 0.044),
                hum=([s * 0.085, 0.402, 0.212], [s * 0.085, 0.266, 0.152], 0.038),
                rad=([s * 0.085, 0.266, 0.152], [s * 0.085, 0.098, 0.194], 0.028),
                fpaw=([s * 0.085, 0.098, 0.194], [s * 0.085, 0.000, 0.236], 0.026),
                fem=([s * 0.084, 0.418, -0.214], [s * 0.088, 0.278, -0.156], 0.052),
                tib=([s * 0.088, 0.278, -0.156], [s * 0.086, 0.146, -0.278], 0.034),
                meta=([s * 0.086, 0.146, -0.278], [s * 0.086, 0.036, -0.260], 0.024),
                hpaw=([s * 0.086, 0.036, -0.260], [s * 0.086, 0.000, -0.222], 0.026),
            )
        L, R = side_pair(+1), side_pair(-1)
        bones = [
            ('pelvis', -1, [0.0, 0.432, -0.222], [0.0, 0.436, -0.068], 0.110),
            ('lumbar', B_PELVIS, [0.0, 0.436, -0.068], [0.0, 0.448, 0.118], 0.105),
            ('thorax', B_LUMBAR, [0.0, 0.448, 0.118], [0.0, 0.492, 0.226], 0.122),
            ('neckLower', B_THORAX, [0.0, 0.492, 0.226], [0.0, 0.546, 0.292], 0.088),
            ('neckUpper', B_NECK_LO, [0.0, 0.546, 0.292], head.tolist(), 0.080),
            ('head', B_NECK_HI, head.tolist(), (head + [0.0, -0.051, 0.204]).tolist(), 0.095),
            ('earL', B_HEAD, L['ear'][0], L['ear'][1], L['ear'][2]),
            ('earR', B_HEAD, R['ear'][0], R['ear'][1], R['ear'][2]),
            ('scapulaL', B_THORAX, L['scap'][0], L['scap'][1], L['scap'][2]),
            ('humerusL', B_SCAP_L, L['hum'][0], L['hum'][1], L['hum'][2]),
            ('radiusL', B_HUM_L, L['rad'][0], L['rad'][1], L['rad'][2]),
            ('frontPawL', B_RAD_L, L['fpaw'][0], L['fpaw'][1], L['fpaw'][2]),
            ('scapulaR', B_THORAX, R['scap'][0], R['scap'][1], R['scap'][2]),
            ('humerusR', B_SCAP_R, R['hum'][0], R['hum'][1], R['hum'][2]),
            ('radiusR', B_HUM_R, R['rad'][0], R['rad'][1], R['rad'][2]),
            ('frontPawR', B_RAD_R, R['fpaw'][0], R['fpaw'][1], R['fpaw'][2]),
            ('femurL', B_PELVIS, L['fem'][0], L['fem'][1], L['fem'][2]),
            ('tibiaL', B_FEM_L, L['tib'][0], L['tib'][1], L['tib'][2]),
            ('metatarsusL', B_TIB_L, L['meta'][0], L['meta'][1], L['meta'][2]),
            ('hindPawL', B_META_L, L['hpaw'][0], L['hpaw'][1], L['hpaw'][2]),
            ('femurR', B_PELVIS, R['fem'][0], R['fem'][1], R['fem'][2]),
            ('tibiaR', B_FEM_R, R['tib'][0], R['tib'][1], R['tib'][2]),
            ('metatarsusR', B_TIB_R, R['meta'][0], R['meta'][1], R['meta'][2]),
            ('hindPawR', B_META_R, R['hpaw'][0], R['hpaw'][1], R['hpaw'][2]),
            ('tail0', B_PELVIS, [0.0, 0.478, -0.302], [0.0, 0.562, -0.382], 0.048),
            ('tail1', B_TAIL0, [0.0, 0.562, -0.382], [0.0, 0.668, -0.365], 0.044),
            ('tail2', B_TAIL1, [0.0, 0.668, -0.365], [0.0, 0.725, -0.268], 0.036),
            ('tail3', B_TAIL2, [0.0, 0.725, -0.268], [0.0, 0.675, -0.175], 0.022),
        ]
        return bones, head

    if kind == 'hare':
        # Japanese Hare (Lepus brachyurus) landmarks in hare bind space (adult scale = 0.49).
        # Semi-crouched neutral bind pose with cleanly separated Z-shaped hind legs,
        # short slender forelegs, rounded arched lumbar, and tall backward-swept V-ears.
        head = np.array([0.0, 0.468, 0.278])
        def side_pair(sign):
            s = float(sign)
            return dict(
                ear=(head + [s * 0.044, 0.068, -0.026], head + [s * 0.088, 0.345, -0.128], 0.024),
                scap=([s * 0.054, 0.385, 0.118], [s * 0.066, 0.282, 0.174], 0.032),
                hum=([s * 0.066, 0.282, 0.174], [s * 0.066, 0.180, 0.128], 0.026),
                rad=([s * 0.066, 0.180, 0.128], [s * 0.066, 0.062, 0.168], 0.020),
                fpaw=([s * 0.066, 0.062, 0.168], [s * 0.066, 0.000, 0.200], 0.020),
                fem=([s * 0.094, 0.342, -0.200], [s * 0.106, 0.252, -0.052], 0.054),
                tib=([s * 0.106, 0.252, -0.052], [s * 0.102, 0.088, -0.272], 0.032),
                meta=([s * 0.102, 0.088, -0.272], [s * 0.102, 0.026, -0.145], 0.022),
                hpaw=([s * 0.102, 0.026, -0.145], [s * 0.102, 0.000, -0.072], 0.022),
            )
        L, R = side_pair(+1), side_pair(-1)
        bones = [
            ('pelvis', -1, [0.0, 0.345, -0.205], [0.0, 0.395, -0.052], 0.112),
            ('lumbar', B_PELVIS, [0.0, 0.395, -0.052], [0.0, 0.340, 0.105], 0.108),
            ('thorax', B_LUMBAR, [0.0, 0.340, 0.105], [0.0, 0.378, 0.194], 0.092),
            ('neckLower', B_THORAX, [0.0, 0.378, 0.194], [0.0, 0.424, 0.240], 0.072),
            ('neckUpper', B_NECK_LO, [0.0, 0.424, 0.240], head.tolist(), 0.068),
            ('head', B_NECK_HI, head.tolist(), (head + [0.0, -0.042, 0.126]).tolist(), 0.078),
            ('earL', B_HEAD, L['ear'][0], L['ear'][1], L['ear'][2]),
            ('earR', B_HEAD, R['ear'][0], R['ear'][1], R['ear'][2]),
            ('scapulaL', B_THORAX, L['scap'][0], L['scap'][1], L['scap'][2]),
            ('humerusL', B_SCAP_L, L['hum'][0], L['hum'][1], L['hum'][2]),
            ('radiusL', B_HUM_L, L['rad'][0], L['rad'][1], L['rad'][2]),
            ('frontPawL', B_RAD_L, L['fpaw'][0], L['fpaw'][1], L['fpaw'][2]),
            ('scapulaR', B_THORAX, R['scap'][0], R['scap'][1], R['scap'][2]),
            ('humerusR', B_SCAP_R, R['hum'][0], R['hum'][1], R['hum'][2]),
            ('radiusR', B_HUM_R, R['rad'][0], R['rad'][1], R['rad'][2]),
            ('frontPawR', B_RAD_R, R['fpaw'][0], R['fpaw'][1], R['fpaw'][2]),
            ('femurL', B_PELVIS, L['fem'][0], L['fem'][1], L['fem'][2]),
            ('tibiaL', B_FEM_L, L['tib'][0], L['tib'][1], L['tib'][2]),
            ('metatarsusL', B_TIB_L, L['meta'][0], L['meta'][1], L['meta'][2]),
            ('hindPawL', B_META_L, L['hpaw'][0], L['hpaw'][1], L['hpaw'][2]),
            ('femurR', B_PELVIS, R['fem'][0], R['fem'][1], R['fem'][2]),
            ('tibiaR', B_FEM_R, R['tib'][0], R['tib'][1], R['tib'][2]),
            ('metatarsusR', B_TIB_R, R['meta'][0], R['meta'][1], R['meta'][2]),
            ('hindPawR', B_META_R, R['hpaw'][0], R['hpaw'][1], R['hpaw'][2]),
            ('tail0', B_PELVIS, [0.0, 0.352, -0.320], [0.0, 0.378, -0.372], 0.044),
            ('tail1', B_TAIL0, [0.0, 0.378, -0.372], [0.0, 0.402, -0.410], 0.040),
            ('tail2', B_TAIL1, [0.0, 0.402, -0.410], [0.0, 0.420, -0.432], 0.030),
            ('tail3', B_TAIL2, [0.0, 0.420, -0.432], [0.0, 0.432, -0.444], 0.016),
        ]
        return bones, head

    if kind == 'cat':
        # Domestic Cat anatomical landmarks in cat bind space (adult scale = 0.56).
        # Head origin matches CompanionFace / CompanionSkull / Scene.msl groom() identically.
        head = np.array([0.0, 0.490, 0.352])
        def side_pair(sign):
            s = float(sign)
            return dict(
                ear=(head + [s * 0.070, 0.074, -0.008], head + [s * 0.113, 0.191, -0.022], 0.020),
                scap=([s * 0.058, 0.414, 0.145], [s * 0.070, 0.312, 0.212], 0.036),
                hum=([s * 0.070, 0.312, 0.212], [s * 0.068, 0.205, 0.158], 0.030),
                rad=([s * 0.068, 0.205, 0.158], [s * 0.068, 0.082, 0.198], 0.022),
                fpaw=([s * 0.068, 0.082, 0.198], [s * 0.068, 0.000, 0.236], 0.021),
                fem=([s * 0.070, 0.344, -0.218], [s * 0.074, 0.228, -0.154], 0.044),
                tib=([s * 0.074, 0.228, -0.154], [s * 0.070, 0.118, -0.278], 0.028),
                meta=([s * 0.070, 0.118, -0.278], [s * 0.070, 0.030, -0.264], 0.020),
                hpaw=([s * 0.070, 0.030, -0.264], [s * 0.070, 0.000, -0.226], 0.021),
            )
        L, R = side_pair(+1), side_pair(-1)
        bones = [
            ('pelvis', -1, [0.0, 0.358, -0.228], [0.0, 0.360, -0.072], 0.092),
            ('lumbar', B_PELVIS, [0.0, 0.360, -0.072], [0.0, 0.352, 0.118], 0.086),
            ('thorax', B_LUMBAR, [0.0, 0.352, 0.118], [0.0, 0.402, 0.226], 0.098),
            ('neckLower', B_THORAX, [0.0, 0.402, 0.226], [0.0, 0.448, 0.292], 0.074),
            ('neckUpper', B_NECK_LO, [0.0, 0.448, 0.292], head.tolist(), 0.068),
            ('head', B_NECK_HI, head.tolist(), (head + [0.0, -0.045, 0.131]).tolist(), 0.086),
            ('earL', B_HEAD, L['ear'][0], L['ear'][1], L['ear'][2]),
            ('earR', B_HEAD, R['ear'][0], R['ear'][1], R['ear'][2]),
            ('scapulaL', B_THORAX, L['scap'][0], L['scap'][1], L['scap'][2]),
            ('humerusL', B_SCAP_L, L['hum'][0], L['hum'][1], L['hum'][2]),
            ('radiusL', B_HUM_L, L['rad'][0], L['rad'][1], L['rad'][2]),
            ('frontPawL', B_RAD_L, L['fpaw'][0], L['fpaw'][1], L['fpaw'][2]),
            ('scapulaR', B_THORAX, R['scap'][0], R['scap'][1], R['scap'][2]),
            ('humerusR', B_SCAP_R, R['hum'][0], R['hum'][1], R['hum'][2]),
            ('radiusR', B_HUM_R, R['rad'][0], R['rad'][1], R['rad'][2]),
            ('frontPawR', B_RAD_R, R['fpaw'][0], R['fpaw'][1], R['fpaw'][2]),
            ('femurL', B_PELVIS, L['fem'][0], L['fem'][1], L['fem'][2]),
            ('tibiaL', B_FEM_L, L['tib'][0], L['tib'][1], L['tib'][2]),
            ('metatarsusL', B_TIB_L, L['meta'][0], L['meta'][1], L['meta'][2]),
            ('hindPawL', B_META_L, L['hpaw'][0], L['hpaw'][1], L['hpaw'][2]),
            ('femurR', B_PELVIS, R['fem'][0], R['fem'][1], R['fem'][2]),
            ('tibiaR', B_FEM_R, R['tib'][0], R['tib'][1], R['tib'][2]),
            ('metatarsusR', B_TIB_R, R['meta'][0], R['meta'][1], R['meta'][2]),
            ('hindPawR', B_META_R, R['hpaw'][0], R['hpaw'][1], R['hpaw'][2]),
            ('tail0', B_PELVIS, [0.0, 0.398, -0.296], [0.0, 0.486, -0.394], 0.036),
            ('tail1', B_TAIL0, [0.0, 0.486, -0.394], [0.0, 0.618, -0.448], 0.032),
            ('tail2', B_TAIL1, [0.0, 0.618, -0.448], [0.0, 0.748, -0.432], 0.027),
            ('tail3', B_TAIL2, [0.0, 0.748, -0.432], [0.0, 0.858, -0.362], 0.018),
        ]
        return bones, head

    if kind == 'fox':
        # Japanese Red Fox (Vulpes vulpes japonica) landmarks in fox bind space (adult scale = 0.86).
        # Slender upright canid build: distinct forward-down femur to crisp stifle (knee),
        # lean tibia angled back to a HIGH sharp hock (calcaneus), and a long nearly vertical
        # metatarsus down to compact oval paws, balanced by a long bushy horizontal tail.
        head = np.array([0.0, 0.595, 0.360])
        def side_pair(sign):
            s = float(sign)
            return dict(
                ear=(head + [s * 0.064, 0.072, -0.014], head + [s * 0.106, 0.212, -0.032], 0.020),
                scap=([s * 0.058, 0.525, 0.148], [s * 0.072, 0.415, 0.214], 0.036),
                hum=([s * 0.072, 0.415, 0.214], [s * 0.070, 0.286, 0.150], 0.030),
                rad=([s * 0.070, 0.286, 0.150], [s * 0.070, 0.108, 0.194], 0.021),
                fpaw=([s * 0.070, 0.108, 0.194], [s * 0.070, 0.000, 0.232], 0.020),
                fem=([s * 0.072, 0.442, -0.220], [s * 0.076, 0.302, -0.138], 0.044),
                tib=([s * 0.076, 0.302, -0.138], [s * 0.072, 0.168, -0.268], 0.027),
                meta=([s * 0.072, 0.168, -0.268], [s * 0.072, 0.036, -0.254], 0.019),
                hpaw=([s * 0.072, 0.036, -0.254], [s * 0.072, 0.000, -0.218], 0.020),
            )
        L, R = side_pair(+1), side_pair(-1)
        bones = [
            ('pelvis', -1, [0.0, 0.452, -0.228], [0.0, 0.454, -0.072], 0.094),
            ('lumbar', B_PELVIS, [0.0, 0.454, -0.072], [0.0, 0.458, 0.118], 0.088),
            ('thorax', B_LUMBAR, [0.0, 0.458, 0.118], [0.0, 0.498, 0.228], 0.102),
            ('neckLower', B_THORAX, [0.0, 0.498, 0.228], [0.0, 0.546, 0.296], 0.076),
            ('neckUpper', B_NECK_LO, [0.0, 0.546, 0.296], head.tolist(), 0.068),
            ('head', B_NECK_HI, head.tolist(), (head + [0.0, -0.056, 0.242]).tolist(), 0.082),
            ('earL', B_HEAD, L['ear'][0], L['ear'][1], L['ear'][2]),
            ('earR', B_HEAD, R['ear'][0], R['ear'][1], R['ear'][2]),
            ('scapulaL', B_THORAX, L['scap'][0], L['scap'][1], L['scap'][2]),
            ('humerusL', B_SCAP_L, L['hum'][0], L['hum'][1], L['hum'][2]),
            ('radiusL', B_HUM_L, L['rad'][0], L['rad'][1], L['rad'][2]),
            ('frontPawL', B_RAD_L, L['fpaw'][0], L['fpaw'][1], L['fpaw'][2]),
            ('scapulaR', B_THORAX, R['scap'][0], R['scap'][1], R['scap'][2]),
            ('humerusR', B_SCAP_R, R['hum'][0], R['hum'][1], R['hum'][2]),
            ('radiusR', B_HUM_R, R['rad'][0], R['rad'][1], R['rad'][2]),
            ('frontPawR', B_RAD_R, R['fpaw'][0], R['fpaw'][1], R['fpaw'][2]),
            ('femurL', B_PELVIS, L['fem'][0], L['fem'][1], L['fem'][2]),
            ('tibiaL', B_FEM_L, L['tib'][0], L['tib'][1], L['tib'][2]),
            ('metatarsusL', B_TIB_L, L['meta'][0], L['meta'][1], L['meta'][2]),
            ('hindPawL', B_META_L, L['hpaw'][0], L['hpaw'][1], L['hpaw'][2]),
            ('femurR', B_PELVIS, R['fem'][0], R['fem'][1], R['fem'][2]),
            ('tibiaR', B_FEM_R, R['tib'][0], R['tib'][1], R['tib'][2]),
            ('metatarsusR', B_TIB_R, R['meta'][0], R['meta'][1], R['meta'][2]),
            ('hindPawR', B_META_R, R['hpaw'][0], R['hpaw'][1], R['hpaw'][2]),
            ('tail0', B_PELVIS, [0.0, 0.448, -0.312], [0.0, 0.415, -0.448], 0.056),
            ('tail1', B_TAIL0, [0.0, 0.415, -0.448], [0.0, 0.352, -0.592], 0.068),
            ('tail2', B_TAIL1, [0.0, 0.352, -0.592], [0.0, 0.288, -0.735], 0.064),
            ('tail3', B_TAIL2, [0.0, 0.288, -0.735], [0.0, 0.242, -0.858], 0.036),
        ]
        return bones, head

    raise ValueError(f"Unsupported rigged kind: {kind}")


def _eval_ellipsoid_pts(pts, center, size, angle=0.0, roll=0.0):
    d = pts - np.asarray(center, dtype=np.float32)
    x, y, z = d[:, 0], d[:, 1], d[:, 2]
    if angle:
        ca, sa = np.cos(angle), np.sin(angle)
        y, z = y * ca - z * sa, y * sa + z * ca
    if roll:
        cr, sr = np.cos(roll), np.sin(roll)
        x, y = x * cr - y * sr, x * sr + y * cr
    return (np.sqrt((x / size[0]) ** 2 + (y / size[1]) ** 2 + (z / size[2]) ** 2) - 1.0) * min(size)


def _eval_capsule_pts(pts, a, b, r0, r1, aspect=(1.0, 1.0)):
    a = np.asarray(a, dtype=np.float32)
    b = np.asarray(b, dtype=np.float32)
    ba = b - a
    L = float(np.linalg.norm(ba))
    if L < 1e-6:
        return np.linalg.norm(pts - a, axis=1) - r0
    v = ba / L
    ref = np.array([1.0, 0.0, 0.0], dtype=np.float32)
    if abs(float(np.dot(v, ref))) > 0.92:
        ref = np.array([0.0, 0.0, 1.0], dtype=np.float32)
    u = ref - np.dot(ref, v) * v
    u /= np.linalg.norm(u)
    w = np.cross(u, v)
    d = pts - a
    along = d @ v
    proj = np.clip(along, 0.0, L)
    t = proj / L
    rad = np.maximum(1e-4, r0 + (r1 - r0) * t)
    pa = (along - proj) / rad
    perp = d - proj[:, None] * v[None, :]
    pu = (perp @ u) / (rad * aspect[0])
    pw = (perp @ w) / (rad * aspect[1])
    return (np.sqrt(pu * pu + pw * pw + pa * pa) - 1.0) * rad * min(1.0, aspect[0], aspect[1])


def compute_skin_weights(mesh, bones, primitives, head, kind, smooth_iters):
    """Compute anatomical 4-bone weights with zero midline tearing and rigid face socket."""
    pts = np.asarray(mesh.vertices, dtype=np.float32)
    n = len(pts)
    dist = np.full((n, BONE_COUNT), 10.0, dtype=np.float32)
    for prim in primitives:
        b = prim[0]
        if prim[1] == 'muscle':
            _, _, center, size, angle, roll = prim
            f = _eval_ellipsoid_pts(pts, center, size, angle, roll)
        else:
            _, _, a, bpt, r0, r1, aspect = prim
            f = _eval_capsule_pts(pts, a, bpt, r0, r1, aspect)
        dist[:, b] = np.minimum(dist[:, b], f)

    dmin = dist.min(axis=1, keepdims=True)
    excess = np.maximum(0.0, dist - dmin)
    sigmas = _bone_sigmas()
    W = np.exp(-excess / sigmas[None, :])
    W[excess > 0.09] = 0.0

    x = pts[:, 0]
    dx, dy, dz = (pts - head[None, :]).T

    # Strict midline guard: bilateral limb and ear weights are identically 0 near x = 0,
    # and any coarse (Far LOD) triangle straddling x = 0 also falls back smoothly to spine bones.
    faces = np.asarray(mesh.faces)
    fx = x[faces]
    cross_tri = (fx.min(axis=1) < 0.0) & (fx.max(axis=1) > 0.0)
    cross_vert_mask = np.zeros(n, dtype=bool)
    if np.any(cross_tri):
        cross_vert_mask[np.unique(faces[cross_tri])] = True

    left_limb_mask = smooth(0.016, 0.052, x) * (~cross_vert_mask).astype(np.float32)
    right_limb_mask = smooth(-0.016, -0.052, x) * (~cross_vert_mask).astype(np.float32)
    left_ear_mask = smooth(0.016, 0.042, x)
    right_ear_mask = smooth(-0.016, -0.042, x)

    def apply_masks(weights):
        for b in LEFT_LIMB_BONES:
            weights[:, b] *= left_limb_mask
        for b in RIGHT_LIMB_BONES:
            weights[:, b] *= right_limb_mask
        weights[:, B_EAR_L] *= left_ear_mask
        weights[:, B_EAR_R] *= right_ear_mask

    # Rigid cranium & face mask: locks orbits, snout, nose, cheeks, lower lip and upper skull
    # strictly to B_HEAD (never bleeding neckUpper into ears or cranium!).
    # Ears blend purely between B_HEAD and B_EAR_L/R.
    if kind in ('dog', 'cat', 'fox'):
        face_lock = smooth(-0.020, 0.030, dz) * smooth(-0.125, -0.080, dy) * (1.0 - smooth(0.058, 0.084, dy))
        cranium_lock = smooth(-0.110, -0.050, dz) * smooth(-0.025, 0.025, dy) * (1.0 - smooth(0.058, 0.084, dy))
        face_lock = np.maximum(face_lock, cranium_lock)
        ear_region = smooth(0.058, 0.088, dy) * smooth(-0.10, -0.03, dz)
    else:
        face_lock = smooth(-0.020, 0.025, dz) * smooth(-0.095, -0.055, dy) * (1.0 - smooth(0.045, 0.070, dy))
        cranium_lock = smooth(-0.105, -0.045, dz) * smooth(-0.020, 0.020, dy) * (1.0 - smooth(0.045, 0.070, dy))
        face_lock = np.maximum(face_lock, cranium_lock)
        ear_region = smooth(0.050, 0.085, dy) * smooth(-0.18, -0.08, dz)

    def apply_head_ear_guards(weights):
        # On ear pinnae, suppress any non-(head, earL, earR) weight so neck rotation never stretches ears!
        keep = np.zeros(BONE_COUNT, dtype=np.float32)
        keep[B_HEAD] = keep[B_EAR_L] = keep[B_EAR_R] = 1.0
        non_head_ear = 1.0 - keep[None, :]
        weights *= (1.0 - ear_region[:, None] * non_head_ear)

    def normalize_rows(weights):
        s = weights.sum(axis=1, keepdims=True)
        bad = (s[:, 0] < 1e-6)
        if np.any(bad):
            # Fallback to nearest spine bone
            spine_dist = dist[bad][:, SPINE_BONES]
            nearest = np.argmin(spine_dist, axis=1)
            weights[bad] = 0.0
            for idx, nb in zip(np.where(bad)[0], nearest):
                weights[idx, SPINE_BONES[nb]] = 1.0
            s = weights.sum(axis=1, keepdims=True)
        return weights / s

    apply_masks(W)
    apply_head_ear_guards(W)
    W = normalize_rows(W)
    if np.any(face_lock > 0):
        W *= (1.0 - face_lock)[:, None]
        W[:, B_HEAD] += face_lock

    # Surface-graph Laplacian smoothing (respects mesh connectivity, never bleeds across air)
    edges = mesh.edges_unique
    rows = np.concatenate([edges[:, 0], edges[:, 1]])
    cols = np.concatenate([edges[:, 1], edges[:, 0]])
    data = np.ones(len(rows), dtype=np.float32)
    A = sparse.csr_matrix((data, (rows, cols)), shape=(n, n))
    deg = np.maximum(1.0, np.asarray(A.sum(axis=1)).ravel())
    D_inv = sparse.diags(1.0 / deg)
    L_op = D_inv @ A

    midline = np.abs(x) <= 0.012
    for _ in range(smooth_iters):
        W = 0.56 * W + 0.44 * (L_op @ W)
        # Re-enforce strict midline limb/ear zero, ear purity, and face lock every pass
        W[midline[:, None] & np.isin(np.arange(BONE_COUNT), LEFT_LIMB_BONES + RIGHT_LIMB_BONES + [B_EAR_L, B_EAR_R])[None, :]] = 0.0
        apply_masks(W)
        apply_head_ear_guards(W)
        W = normalize_rows(W)
        W *= (1.0 - face_lock)[:, None]
        W[:, B_HEAD] += face_lock

    # Top-4 bone selection (sorted descending) & exact uint8 quantization summing to 255
    top_idx = np.argsort(-W, axis=1)[:, :4]
    top_w = np.take_along_axis(W, top_idx, axis=1)
    top_sum = top_w.sum(axis=1, keepdims=True)
    top_w = np.where(top_sum > 1e-6, top_w / np.maximum(top_sum, 1e-6), np.array([1, 0, 0, 0], dtype=np.float32))

    scaled = top_w * 255.0
    q = np.floor(scaled).astype(np.int32)
    rem = 255 - q.sum(axis=1)
    frac = scaled - q
    order = np.argsort(-frac, axis=1)
    for k in range(4):
        need = rem > 0
        if not np.any(need):
            break
        idxs = np.where(need)[0]
        q[idxs, order[idxs, k]] += 1
        rem[idxs] -= 1
    assert np.all(q.sum(axis=1) == 255)
    # Zero out unused joint slots cleanly
    joints_u8 = top_idx.astype(np.uint8)
    weights_u8 = q.astype(np.uint8)
    joints_u8[weights_u8 == 0] = 0

    # Verification: zero bilateral limb weight on midline vertices
    limb_set = set(LEFT_LIMB_BONES + RIGHT_LIMB_BONES)
    mid_verts = np.where(np.abs(x) <= 0.012)[0]
    for vi in mid_verts:
        for k in range(4):
            if weights_u8[vi, k] > 0 and int(joints_u8[vi, k]) in limb_set:
                raise AssertionError(f"Midline vertex {vi} (x={x[vi]:.4f}) has limb bone {joints_u8[vi, k]}")

    # Report midline-crossing triangle max limb weight
    max_cross_limb = 0.0
    if np.any(cross_tri):
        cross_v = np.unique(faces[cross_tri])
        limb_w = W[cross_v][:, LEFT_LIMB_BONES + RIGHT_LIMB_BONES].sum(axis=1)
        max_cross_limb = float(limb_w.max())
    print(f"  [{kind}] midline-crossing tris: {int(cross_tri.sum())}, max limb weight on crossing verts: {max_cross_limb:.4f}")
    return joints_u8, weights_u8


def bake_ao(grid, lo, step, m):
    normal = m.vertex_normals
    origin = m.vertices
    ao = np.zeros(len(origin))
    total = np.zeros(len(origin))
    for ray in range(32):
        a = 2.39996323 * ray
        b = 1 - 2 * (ray + .5) / 32
        r = np.sqrt(1 - b * b)
        d = np.array([np.cos(a) * r, b, np.sin(a) * r])
        cosine = np.maximum(0, normal @ d)
        weight = np.zeros(len(origin))
        for reach in [.010, .024, .051, .092]:
            sample = (origin + normal * .003 + reach * d - lo) / step
            sdf = map_coordinates(grid, sample.T, order=1, cval=.1)
            weight = np.maximum(weight, smooth(.005, -.004, sdf) * (1 - reach / .133))
        total += cosine
        ao += weight * cosine
    if total.min() < .01:
        raise ValueError("zero normal")
    return ao / total


def make_rigged(kind):
    dog = kind == 'dog'
    cat = kind == 'cat'
    fox = kind == 'fox'
    hare = kind == 'hare'
    companion = dog or cat
    bones, head = build_skeleton(kind)
    bone_map = {b[0]: (np.array(b[2], dtype=np.float32), np.array(b[3], dtype=np.float32)) for b in bones}

    lo = np.array([-.20, -.04, -.46], dtype=np.float32)
    hi = np.array([.20, 1.08, .78], dtype=np.float32)
    step = .0028 if companion else .0030
    grid = np.ones(tuple(np.ceil((hi - lo) / step).astype(int)), np.float32)
    primitives = []

    def muscle(center, size, k=.019, angle=0.0, roll=0.0, subtract=False, bone=B_THORAX):
        center = np.asarray(center, dtype=np.float32)
        if not subtract:
            primitives.append((bone, 'muscle', center.copy(), tuple(float(s) for s in size), float(angle), float(roll)))
        d = max(size) + k
        low = np.maximum(0, np.floor((center - lo - d) / step).astype(int))
        high = np.minimum(grid.shape, np.ceil((center - lo + d) / step).astype(int))
        slices = tuple(slice(a, b) for a, b in zip(low, high))
        x, y, z = np.ogrid[slices]
        x = x * step + lo[0] - center[0]
        y = y * step + lo[1] - center[1]
        z = z * step + lo[2] - center[2]
        if angle:
            ca, sa = np.cos(angle), np.sin(angle)
            y, z = y * ca - z * sa, y * sa + z * ca
        if roll:
            cr, sr = np.cos(roll), np.sin(roll)
            x, y = x * cr - y * sr, x * sr + y * cr
        field = (np.sqrt((x / size[0]) ** 2 + (y / size[1]) ** 2 + (z / size[2]) ** 2) - 1) * min(size)
        old = grid[slices]
        if subtract:
            old = -old
        soft = np.maximum(0, k - np.abs(field - old)) / k
        grid[slices] = (np.minimum(old, field) - soft ** 2 * k * .25) * (-1 if subtract else 1)

    def capsule(a, bpt, r0, r1, k=.018, aspect=(1.0, 1.0), bone=B_THORAX):
        a = np.asarray(a, dtype=np.float32)
        bpt = np.asarray(bpt, dtype=np.float32)
        primitives.append((bone, 'capsule', a.copy(), bpt.copy(), float(r0), float(r1), tuple(float(v) for v in aspect)))
        ba = bpt - a
        L = float(np.linalg.norm(ba))
        v = ba / max(L, 1e-6)
        ref = np.array([1.0, 0.0, 0.0], dtype=np.float32)
        if abs(float(np.dot(v, ref))) > 0.92:
            ref = np.array([0.0, 0.0, 1.0], dtype=np.float32)
        u = ref - np.dot(ref, v) * v
        u /= np.linalg.norm(u)
        w = np.cross(u, v)
        rmax = max(r0, r1) * max(1.0, aspect[0], aspect[1]) + k + 0.015
        pmin = np.minimum(a, bpt) - rmax
        pmax = np.maximum(a, bpt) + rmax
        low = np.maximum(0, np.floor((pmin - lo) / step).astype(int))
        high = np.minimum(grid.shape, np.ceil((pmax - lo) / step).astype(int))
        slices = tuple(slice(s0, s1) for s0, s1 in zip(low, high))
        x, y, z = np.ogrid[slices]
        dx = x * step + lo[0] - a[0]
        dy = y * step + lo[1] - a[1]
        dz = z * step + lo[2] - a[2]
        along = dx * v[0] + dy * v[1] + dz * v[2]
        proj = np.clip(along, 0.0, L)
        t = proj / max(L, 1e-6)
        rad = np.maximum(1e-4, r0 + (r1 - r0) * t)
        pa = (along - proj) / rad
        px = dx - proj * v[0]
        py = dy - proj * v[1]
        pz = dz - proj * v[2]
        pu = (px * u[0] + py * u[1] + pz * u[2]) / (rad * aspect[0])
        pw = (px * w[0] + py * w[1] + pz * w[2]) / (rad * aspect[1])
        field = (np.sqrt(pu * pu + pw * pw + pa * pa) - 1.0) * rad * min(1.0, aspect[0], aspect[1])
        old = grid[slices]
        soft = np.maximum(0, k - np.abs(field - old)) / k
        grid[slices] = np.minimum(old, field) - soft ** 2 * k * .25

    def face(x, y, z, size, k=.019, angle=0.0, roll=0.0, subtract=False, bone=B_HEAD):
        muscle(head + [x, y, z], size, k, angle, roll, subtract, bone=bone)

    if dog:
        h = .422
        # Trunk: pelvis, athletic tucked lumbar, deep chest/ribcage, smooth withers & muscular Shiba neck
        muscle((0, h + .004, -.222), (.122, .142, .148), .048, 0.0, 0.0, bone=B_PELVIS)
        muscle((0, h + .012, -.068), (.106, .122, .225), .058, 0.0, 0.0, bone=B_LUMBAR)
        muscle((0, h - .014, .118), (.122, .162, .205), .055, .05, 0.0, bone=B_THORAX)
        # Neck lower & upper (smooth anatomical arc, no sharp withers hump)
        muscle((0, h + .056, .222), (.104, .152, .112), .055, .44, 0.0, bone=B_NECK_LO)
        muscle((0, h + .112, .286), (.092, .118, .116), .048, .30, 0.0, bone=B_NECK_HI)
        # Tail root stump blended smoothly into rump
        muscle((0, .472, -.304), (.054, .056, .062), .028, 0.0, 0.0, bone=B_TAIL0)

        # Shiba Inu skull & muzzle (preserved identically to align with CompanionFace, CompanionSkull & groom)
        face(0, .024, -.006, (.112, .108, .114), .037, bone=B_HEAD)
        face(0, -.036, .012, (.108, .082, .083), .035, bone=B_HEAD)
        face(0, -.039, .12, (.045, .035, .082), .019, -.205, bone=B_HEAD)
        face(0, -.058, .117, (.057, .038, .084), .026, -.16, bone=B_HEAD)
        face(0, -.093, .116, (.046, .026, .076), .012, -.15, bone=B_HEAD)

        for s, tag in [(1, 'L'), (-1, 'R')]:
            ear_b = B_EAR_L if s > 0 else B_EAR_R
            face(s * .060, -.031, .047, (.055, .049, .056), .031, bone=B_HEAD)
            face(s * .049, .017, .068, (.044, .030, .032), .027, 0.0, -s * .21, bone=B_HEAD)
            face(s * .026, -.057, .155, (.035, .036, .047), .013, -.11, bone=B_HEAD)
            face(s * .046, .000, .11, (.027, .020, .023), .012, 0.0, -s * .14, subtract=True, bone=B_HEAD)
            for j in range(17):
                u = j / 16
                ex = .071 + .024 * u + .007 * np.sin(2.5 * u)
                ey = .074 + .109 * u
                ez = -.008 - .014 * u + .016 * np.sin(u * 2.3)
                face(s * ex, ey, ez, (.058 - .051 * u, .034 - .022 * u, .033 - .024 * u), .006,
                     bone=B_HEAD if u < 0.12 else ear_b)
            face(s * .084, .130, .022, (.027, .053, .024), .004, -.13, -s * .18, subtract=True, bone=ear_b)
            face(s * .060, .101, .013, (.010, .035, .011), .006, -.14, -s * .19, bone=ear_b)

            # Forelimb sculpted strictly along scapula -> humerus -> radius -> frontPaw
            b_scap = B_SCAP_L if s > 0 else B_SCAP_R
            b_hum = B_HUM_L if s > 0 else B_HUM_R
            b_rad = B_RAD_L if s > 0 else B_RAD_R
            b_fpaw = B_FPAW_L if s > 0 else B_FPAW_R
            sh0, sh1 = bone_map[f'scapula{tag}']
            hu0, hu1 = bone_map[f'humerus{tag}']
            ra0, ra1 = bone_map[f'radius{tag}']
            fp0, fp1 = bone_map[f'frontPaw{tag}']
            capsule(sh0, sh1, .044, .050, .036, aspect=(0.86, 1.28), bone=b_scap)
            capsule(hu0, hu1, .044, .036, .026, aspect=(0.90, 1.15), bone=b_hum)
            capsule(ra0, ra1, .034, .024, .018, aspect=(0.92, 1.08), bone=b_rad)
            capsule(fp0, np.array([fp1[0], 0.036, fp1[2] - 0.012]), .024, .023, .012, aspect=(0.95, 1.05), bone=b_fpaw)
            # Front paw pad + 3 toes resting on y = 0
            muscle((fp1[0], .041, fp1[2]), (.038, .033, .058), .012, bone=b_fpaw)
            for j in [-1, 0, 1]:
                muscle((fp1[0] + j * .021, .026, fp1[2] + .036 - .01 * abs(j)), (.017, .021, .032), .004, bone=b_fpaw)

            # Hindlimb sculpted strictly along femur -> tibia -> metatarsus -> hindPaw
            b_fem = B_FEM_L if s > 0 else B_FEM_R
            b_tib = B_TIB_L if s > 0 else B_TIB_R
            b_meta = B_META_L if s > 0 else B_META_R
            b_hpaw = B_HPAW_L if s > 0 else B_HPAW_R
            fe0, fe1 = bone_map[f'femur{tag}']
            ti0, ti1 = bone_map[f'tibia{tag}']
            me0, me1 = bone_map[f'metatarsus{tag}']
            hp0, hp1 = bone_map[f'hindPaw{tag}']
            capsule(fe0, fe1, .058, .046, .036, aspect=(0.86, 1.32), bone=b_fem)
            capsule(ti0, ti1, .042, .028, .020, aspect=(0.88, 1.16), bone=b_tib)
            # Hock prominence (calcaneus)
            muscle(ti1, (.027, .034, .034), .014, bone=b_meta)
            capsule(me0, me1, .025, .022, .012, aspect=(0.92, 1.08), bone=b_meta)
            # Hind paw pad + 3 toes resting on y = 0
            paw_z = -0.252
            muscle((hp1[0], .041, paw_z), (.038, .033, .058), .012, bone=b_hpaw)
            for j in [-1, 0, 1]:
                muscle((hp1[0] + j * .021, .026, paw_z + .036 - .01 * abs(j)), (.017, .021, .032), .004, bone=b_hpaw)

    elif cat:
        h = .344
        # Supple feline trunk: sleek slightly higher pelvis, long flexible lumbar, narrow chest, smooth neck
        muscle((0, h + .008, -.226), (.098, .128, .145), .046, 0.0, 0.0, bone=B_PELVIS)
        muscle((0, h + .012, -.068), (.084, .106, .225), .056, 0.0, 0.0, bone=B_LUMBAR)
        muscle((0, h - .008, .122), (.098, .138, .195), .052, .05, 0.0, bone=B_THORAX)
        muscle((0, h + .056, .222), (.084, .126, .104), .050, .44, 0.0, bone=B_NECK_LO)
        muscle((0, h + .102, .288), (.076, .102, .106), .044, .28, 0.0, bone=B_NECK_HI)
        # Tail root stump blended smoothly into rump
        muscle((0, .392, -.296), (.040, .042, .048), .024, 0.0, 0.0, bone=B_TAIL0)

        # Feline skull & compact muzzle (preserved identically to align with CompanionFace, CompanionSkull & groom)
        face(0, .024, -.006, (.112, .106, .111), .037, bone=B_HEAD)
        face(0, -.036, .012, (.105, .071, .077), .035, bone=B_HEAD)
        face(0, -.019, .087, (.028, .053, .043), .014, -.29, bone=B_HEAD)
        face(0, -.091, .074, (.043, .026, .049), .014, -.08, bone=B_HEAD)

        for s, tag in [(1, 'L'), (-1, 'R')]:
            ear_b = B_EAR_L if s > 0 else B_EAR_R
            face(s * .060, -.031, .047, (.052, .049, .056), .031, bone=B_HEAD)
            face(s * .049, .017, .068, (.044, .030, .032), .027, 0.0, -s * .21, bone=B_HEAD)
            face(s * .022, -.061, .099, (.032, .030, .039), .008, bone=B_HEAD)
            face(s * .043, .001, .112, (.029, .023, .026), .013, 0.0, -s * .19, subtract=True, bone=B_HEAD)
            for j in range(17):
                u = j / 16
                ex = .071 + .042 * u + .007 * np.sin(2.5 * u)
                ey = .074 + .117 * u
                ez = -.008 - .014 * u + .016 * np.sin(u * 2.3)
                face(s * ex, ey, ez, (.058 - .051 * u, .034 - .022 * u, .033 - .024 * u), .006,
                     bone=B_HEAD if u < 0.12 else ear_b)
            face(s * .094, .130, .022, (.027, .053, .024), .004, -.13, -s * .29, subtract=True, bone=ear_b)
            face(s * .060, .101, .013, (.010, .035, .011), .006, -.14, -s * .19, bone=ear_b)

            # Agile slender feline forelimb: scapula -> humerus -> radius -> dainty front paw
            b_scap = B_SCAP_L if s > 0 else B_SCAP_R
            b_hum = B_HUM_L if s > 0 else B_HUM_R
            b_rad = B_RAD_L if s > 0 else B_RAD_R
            b_fpaw = B_FPAW_L if s > 0 else B_FPAW_R
            sh0, sh1 = bone_map[f'scapula{tag}']
            hu0, hu1 = bone_map[f'humerus{tag}']
            ra0, ra1 = bone_map[f'radius{tag}']
            fp0, fp1 = bone_map[f'frontPaw{tag}']
            capsule(sh0, sh1, .038, .042, .032, aspect=(0.84, 1.26), bone=b_scap)
            capsule(hu0, hu1, .036, .028, .022, aspect=(0.90, 1.14), bone=b_hum)
            capsule(ra0, ra1, .027, .020, .015, aspect=(0.92, 1.08), bone=b_rad)
            capsule(fp0, np.array([fp1[0], 0.030, fp1[2] - 0.010]), .020, .019, .010, aspect=(0.95, 1.05), bone=b_fpaw)
            muscle((fp1[0], .033, fp1[2]), (.032, .027, .048), .010, bone=b_fpaw)
            for j in [-1, 0, 1]:
                muscle((fp1[0] + j * .018, .021, fp1[2] + .030 - .008 * abs(j)), (.014, .018, .026), .004, bone=b_fpaw)

            # Supple feline hindlimb: femur -> tibia -> metatarsus -> dainty hind paw
            b_fem = B_FEM_L if s > 0 else B_FEM_R
            b_tib = B_TIB_L if s > 0 else B_TIB_R
            b_meta = B_META_L if s > 0 else B_META_R
            b_hpaw = B_HPAW_L if s > 0 else B_HPAW_R
            fe0, fe1 = bone_map[f'femur{tag}']
            ti0, ti1 = bone_map[f'tibia{tag}']
            me0, me1 = bone_map[f'metatarsus{tag}']
            hp0, hp1 = bone_map[f'hindPaw{tag}']
            capsule(fe0, fe1, .050, .038, .032, aspect=(0.84, 1.30), bone=b_fem)
            capsule(ti0, ti1, .035, .022, .016, aspect=(0.88, 1.15), bone=b_tib)
            muscle(ti1, (.022, .028, .028), .011, bone=b_meta)
            capsule(me0, me1, .021, .018, .010, aspect=(0.92, 1.08), bone=b_meta)
            paw_z = -0.246
            muscle((hp1[0], .033, paw_z), (.032, .027, .048), .010, bone=b_hpaw)
            for j in [-1, 0, 1]:
                muscle((hp1[0] + j * .018, .021, paw_z + .030 - .008 * abs(j)), (.014, .018, .026), .004, bone=b_hpaw)

    elif fox:
        # Japanese Red Fox (Vulpes vulpes japonica): sleek athletic trunk, long pointed vulpine muzzle,
        # tall triangular ears, tall straight forelegs, and upright canid hindlegs with crisp forward stifle,
        # lean tibia, high sharp hock, and long nearly vertical metatarsus (fixes legacy inverted-pitch bug!).
        muscle((0, .446, -.226), (.096, .124, .145), .044, 0.0, 0.0, bone=B_PELVIS)
        muscle((0, .450, -.068), (.082, .106, .225), .052, 0.0, 0.0, bone=B_LUMBAR)
        muscle((0, .436, .118), (.096, .142, .196), .050, .06, 0.0, bone=B_THORAX)
        muscle((0, .498, .228), (.080, .134, .102), .048, .44, 0.0, bone=B_NECK_LO)
        muscle((0, .548, .296), (.072, .102, .106), .042, .28, 0.0, bone=B_NECK_HI)
        # Bushy tail root stump blended smoothly into pelvis
        muscle((0, .448, -.310), (.054, .054, .062), .028, 0.0, 0.0, bone=B_TAIL0)

        # Vulpine skull: narrow cranium, pronounced cheek ruff, long sharp tapering muzzle
        face(0, .018, -.014, (.094, .092, .106), .032, bone=B_HEAD)
        face(0, -.032, .016, (.092, .068, .080), .028, bone=B_HEAD)
        face(0, -.036, .118, (.044, .036, .096), .018, -.16, bone=B_HEAD)
        face(0, -.054, .158, (.034, .028, .088), .016, -.12, bone=B_HEAD)
        face(0, -.084, .132, (.034, .020, .092), .012, -.14, bone=B_HEAD)

        for s, tag in [(1, 'L'), (-1, 'R')]:
            ear_b = B_EAR_L if s > 0 else B_EAR_R
            face(s * .058, -.032, .036, (.054, .044, .054), .026, bone=B_HEAD)
            face(s * .044, .018, .066, (.038, .026, .032), .020, 0.0, -s * .20, bone=B_HEAD)
            face(s * .020, -.058, .196, (.024, .024, .038), .010, -.10, bone=B_HEAD)
            face(s * .044, .003, .096, (.024, .018, .022), .010, 0.0, -s * .18, subtract=True, bone=B_HEAD)
            # Large tall pointed triangular fox ears
            for j in range(18):
                u = j / 17.0
                ex = .064 + .042 * u + .006 * np.sin(2.4 * u)
                ey = .072 + .142 * u
                ez = -.012 - .020 * u + .014 * np.sin(u * 2.2)
                face(s * ex, ey, ez, (.056 - .050 * u, .034 - .022 * u, .034 - .025 * u), .006,
                     bone=B_HEAD if u < 0.12 else ear_b)
            face(s * .086, .148, .016, (.028, .066, .024), .005, -.14, -s * .22, subtract=True, bone=ear_b)

            # Tall slender canid forelimb
            b_scap = B_SCAP_L if s > 0 else B_SCAP_R
            b_hum = B_HUM_L if s > 0 else B_HUM_R
            b_rad = B_RAD_L if s > 0 else B_RAD_R
            b_fpaw = B_FPAW_L if s > 0 else B_FPAW_R
            sh0, sh1 = bone_map[f'scapula{tag}']
            hu0, hu1 = bone_map[f'humerus{tag}']
            ra0, ra1 = bone_map[f'radius{tag}']
            fp0, fp1 = bone_map[f'frontPaw{tag}']
            capsule(sh0, sh1, .038, .040, .030, aspect=(0.82, 1.24), bone=b_scap)
            capsule(hu0, hu1, .035, .028, .022, aspect=(0.88, 1.12), bone=b_hum)
            capsule(ra0, ra1, .025, .018, .014, aspect=(0.90, 1.08), bone=b_rad)
            capsule(fp0, np.array([fp1[0], 0.032, fp1[2] - 0.010]), .018, .018, .010, aspect=(0.94, 1.06), bone=b_fpaw)
            muscle((fp1[0], .032, fp1[2] - 0.002), (.028, .025, .046), .010, bone=b_fpaw)
            for j in [-1, 0, 1]:
                muscle((fp1[0] + j * .016, .020, fp1[2] + .028 - .008 * abs(j)), (.013, .016, .026), .004, bone=b_fpaw)

            # Tall crisp canid hindlimb: clear forward-pointing stifle, lean tibia, high sharp hock, long upright metatarsus
            b_fem = B_FEM_L if s > 0 else B_FEM_R
            b_tib = B_TIB_L if s > 0 else B_TIB_R
            b_meta = B_META_L if s > 0 else B_META_R
            b_hpaw = B_HPAW_L if s > 0 else B_HPAW_R
            fe0, fe1 = bone_map[f'femur{tag}']
            ti0, ti1 = bone_map[f'tibia{tag}']
            me0, me1 = bone_map[f'metatarsus{tag}']
            hp0, hp1 = bone_map[f'hindPaw{tag}']
            capsule(fe0, fe1, .048, .036, .030, aspect=(0.82, 1.32), bone=b_fem)
            capsule(ti0, ti1, .033, .020, .016, aspect=(0.86, 1.16), bone=b_tib)
            # Crisp high calcaneal hock prominence
            muscle(ti1, (.021, .028, .028), .010, bone=b_meta)
            # Long slender upright metatarsus
            capsule(me0, me1, .019, .017, .010, aspect=(0.92, 1.08), bone=b_meta)
            # Compact oval hind paw resting on y = 0
            paw_z = -0.244
            muscle((hp1[0], .032, paw_z), (.028, .025, .046), .010, bone=b_hpaw)
            for j in [-1, 0, 1]:
                muscle((hp1[0] + j * .016, .020, paw_z + .028 - .008 * abs(j)), (.013, .016, .026), .004, bone=b_hpaw)

    elif hare:
        # Japanese Hare (Lepus brachyurus): rounded high-arched lumbar & strong haunches,
        # slender compact chest, deeply folded Z-shaped hind legs, short delicate forelegs,
        # Roman-nosed lagomorph skull, and tall backward-swept hollow V-ears.
        # Haunches / pelvis
        muscle((0, .355, -.205), (.118, .148, .155), .045, .14, 0.0, bone=B_PELVIS)
        # High arched lumbar back (characteristic hare hump)
        muscle((0, .385, -.055), (.112, .152, .188), .055, -.12, 0.0, bone=B_LUMBAR)
        # Compact tapered ribcage / chest
        muscle((0, .332, .102), (.092, .122, .152), .048, .22, 0.0, bone=B_THORAX)
        # Short muscular neck bridging into skull
        muscle((0, .378, .192), (.076, .096, .092), .042, .38, 0.0, bone=B_NECK_LO)
        muscle((0, .426, .240), (.072, .086, .088), .038, .22, 0.0, bone=B_NECK_HI)
        # Tail root stump
        muscle((0, .352, -.322), (.042, .044, .048), .022, 0.0, 0.0, bone=B_TAIL0)

        # Lagomorph skull: rounded cranium, arched Roman nasal bridge, soft jowls, compact split muzzle
        face(0, .016, -.016, (.086, .086, .098), .030, bone=B_HEAD)
        face(0, -.026, .016, (.084, .064, .076), .028, bone=B_HEAD)
        # Roman nasal bridge (slightly convex profile)
        face(0, -.014, .068, (.044, .044, .068), .022, -.32, bone=B_HEAD)
        face(0, -.042, .086, (.046, .036, .054), .020, -.12, bone=B_HEAD)
        # Lower jaw
        face(0, -.068, .066, (.038, .022, .052), .014, -.10, bone=B_HEAD)

        for s, tag in [(1, 'L'), (-1, 'R')]:
            ear_b = B_EAR_L if s > 0 else B_EAR_R
            # Cheek jowl, brow ridge, whisker pad, lateral eye socket
            face(s * .050, -.026, .032, (.044, .040, .048), .024, bone=B_HEAD)
            face(s * .044, .024, .044, (.038, .026, .032), .018, 0.0, -s * .22, bone=B_HEAD)
            face(s * .022, -.048, .106, (.026, .024, .032), .010, bone=B_HEAD)
            # Shallow eye orbit (more lateral than dog)
            face(s * .048, .004, .064, (.022, .019, .024), .010, 0.0, -s * .35, subtract=True, bone=B_HEAD)

            # Tall, gracefully curved hollow hare pinnae swept back & slightly outward
            e0, e1 = bone_map[f'ear{tag}']
            ear_vec = e1 - e0
            for j in range(18):
                u = j / 17.0
                pos = e0 + ear_vec * u
                # Gentle natural bow
                pos = pos + np.array([s * 0.010 * np.sin(u * np.pi), 0.0, 0.014 * np.sin(u * np.pi)])
                # Wider mid-ear (spoon-shaped hare pinna), tapering smoothly to rounded tip
                w_lat = (0.022 + 0.016 * np.sin(u * np.pi)) * (1.0 - 0.58 * u * u)
                w_len = 0.026 * (1.0 - 0.45 * u)
                w_thk = (0.024 + 0.012 * np.sin(u * np.pi)) * (1.0 - 0.62 * u * u)
                muscle(pos, (w_lat, w_len, w_thk), .007, angle=.34, roll=-s * .20,
                       bone=B_HEAD if u < 0.10 else ear_b)
            # Hollow the front-inner face of the ear pinna
            for j in range(3, 15):
                u = j / 17.0
                pos = e0 + ear_vec * u + np.array([s * (0.008 + 0.008 * np.sin(u * np.pi)), 0.0, 0.020 + 0.010 * np.sin(u * np.pi)])
                w_lat = (0.015 + 0.010 * np.sin(u * np.pi)) * (1.0 - 0.55 * u * u)
                muscle(pos, (w_lat, 0.022, 0.016), .005, angle=.34, roll=-s * .20, subtract=True, bone=ear_b)

            # Slender, shorter forelimb: scapula -> humerus -> radius -> small front paw
            b_scap = B_SCAP_L if s > 0 else B_SCAP_R
            b_hum = B_HUM_L if s > 0 else B_HUM_R
            b_rad = B_RAD_L if s > 0 else B_RAD_R
            b_fpaw = B_FPAW_L if s > 0 else B_FPAW_R
            sh0, sh1 = bone_map[f'scapula{tag}']
            hu0, hu1 = bone_map[f'humerus{tag}']
            ra0, ra1 = bone_map[f'radius{tag}']
            fp0, fp1 = bone_map[f'frontPaw{tag}']
            capsule(sh0, sh1, .034, .036, .028, aspect=(0.82, 1.25), bone=b_scap)
            capsule(hu0, hu1, .031, .025, .020, aspect=(0.88, 1.12), bone=b_hum)
            capsule(ra0, ra1, .024, .017, .014, aspect=(0.90, 1.08), bone=b_rad)
            capsule(fp0, np.array([fp1[0], 0.028, fp1[2] - 0.010]), .017, .017, .010, bone=b_fpaw)
            muscle((fp1[0], .028, fp1[2] - 0.004), (.024, .022, .038), .008, bone=b_fpaw)
            for j in [-1, 0, 1]:
                muscle((fp1[0] + j * .013, .020, fp1[2] + .022 - .006 * abs(j)), (.011, .014, .022), .003, bone=b_fpaw)

            # Huge powerful Z-shaped hindlimb: broad thigh -> long angled tibia -> prominent hock -> long hind foot
            b_fem = B_FEM_L if s > 0 else B_FEM_R
            b_tib = B_TIB_L if s > 0 else B_TIB_R
            b_meta = B_META_L if s > 0 else B_META_R
            b_hpaw = B_HPAW_L if s > 0 else B_HPAW_R
            fe0, fe1 = bone_map[f'femur{tag}']
            ti0, ti1 = bone_map[f'tibia{tag}']
            me0, me1 = bone_map[f'metatarsus{tag}']
            hp0, hp1 = bone_map[f'hindPaw{tag}']
            # Muscular haunch/femur
            capsule(fe0, fe1, .062, .048, .034, aspect=(0.82, 1.38), bone=b_fem)
            # Long powerful calf/tibia tapering cleanly toward calcaneal hock
            capsule(ti0, ti1, .044, .024, .018, aspect=(0.84, 1.20), bone=b_tib)
            # Prominent calcaneal hock (heel)
            muscle(ti1, (.024, .028, .030), .011, bone=b_meta)
            # Long slender hind foot (metatarsus) running forward-down
            capsule(me0, me1, .022, .021, .010, aspect=(0.95, 1.05), bone=b_meta)
            # Long hind toes resting flat on y = 0
            capsule(me1, np.array([hp1[0], 0.024, hp1[2] - 0.012]), .021, .017, .009, aspect=(1.12, 0.88), bone=b_hpaw)
            for j in [-1, 0, 1]:
                muscle((hp1[0] + j * .015, .020, hp1[2] + .004 - .008 * abs(j)), (.012, .015, .032), .004, bone=b_hpaw)

    v, f, _, _ = marching_cubes(grid, 0)
    mesh = trimesh.Trimesh(v * step + lo, f)
    mesh = max(mesh.split(only_watertight=False), key=lambda m: len(m.faces))
    mesh.fix_normals()

    lod_spec = [('Near', 35500 if companion else 30000, 6), ('Far', 2600 if companion else 2200, 3)]
    for level, count, smooth_iters in lod_spec:
        m = mesh.simplify_quadric_decimation(face_count=count)
        m = max(m.split(only_watertight=False), key=lambda part: len(part.faces))
        m.fix_normals()
        if not (m.is_watertight and m.is_winding_consistent):
            raise ValueError(f"invalid {kind}{level} topology")

        x, y, z = m.vertices.T
        ax = np.abs(x)
        dx, dy, dz = (m.vertices - head).T

        def bell(q):
            return np.exp(-q * q)

        if dog:
            h = .422
            ventral = smooth(h - .061, h - .142, y) * smooth(.255, .17, np.abs(z)) * smooth(.104, .065, ax)
            ear = smooth(.060, .11, dy) * smooth(.029, .011, dz)
            inside = ear * smooth(-.012, .003, dz) * bell((ax - .092) / .038)
            sep = np.clip((y - h + .08) / .20, 0., 1.)
            c = np.tile([.634, .37, .178], (len(x), 1))
            c = mix(c, [.452, .211, .067], .62 * sep * smooth(.37, .07, z))
            cream = np.array([.913, .831, .72])
            bib = smooth(.22, .325, z) * smooth(-.025, -.101, dy) * smooth(.118, .067, ax)
            cheek = smooth(-.015, -.066, dy + .14 * (ax - .075)) * smooth(.0, .060, dz) * smooth(.15, .094, ax)
            stop = smooth(.120, .193, dz) * smooth(-.019, -.06, dy)
            jaw = smooth(.301, .378, z) * smooth(-.044, -.096, dy)
            c = mix(c, cream, np.maximum.reduce([ventral, bib, cheek, stop, jaw, smooth(.146, .047, y)]))
            c = mix(c, cream, .83 * bell((ax - .053) / .019) * bell((dy - .032 - .132 * (ax - .05)) / .011) * smooth(.038, .067, dz))
            orbit = np.hypot(ax - .046, dy + .001)
            c = mix(c, [.19, .103, .066], .79 * smooth(.034, .011, orbit) * smooth(.045, .078, dz))
            c = mix(c, [.239, .116, .067], .80 * ear)
            c = mix(c, [.775, .486, .315], inside)
            ao = bake_ao(grid, lo, step, m)
            c *= (1 - .69 * ao)[:, None]
        elif cat:
            h = .344
            ventral = smooth(h - .061, h - .142, y) * smooth(.255, .17, np.abs(z)) * smooth(.104, .065, ax)
            ear = smooth(.060, .11, dy) * smooth(.029, .011, dz)
            inside = ear * smooth(-.012, .003, dz) * bell((ax - .092) / .038)
            sep = np.clip((y - h + .08) / .20, 0., 1.)
            c = np.tile([.509, .459, .412], (len(x), 1))
            c = mix(c, [.32, .269, .24], .62 * sep * smooth(.37, .07, z))
            cream = np.array([.879, .853, .803])
            bib = smooth(.22, .325, z) * smooth(-.025, -.101, dy) * smooth(.118, .067, ax)
            cheek = smooth(-.015, -.066, dy + .14 * (ax - .075)) * smooth(.0, .060, dz) * smooth(.15, .094, ax)
            stop = smooth(.087, .132, dz) * smooth(-.009, -.057, dy)
            jaw = smooth(.301, .378, z) * smooth(-.044, -.096, dy)
            c = mix(c, cream, np.maximum.reduce([ventral, bib, cheek, stop, jaw, smooth(.146, .047, y)]))
            c = mix(c, cream, .74 * bell((ax - .042) / .028) * bell((dy + .011) / .029) * smooth(.045, .079, dz))
            orbit = np.hypot(ax - .043, dy + .001)
            c = mix(c, [.19, .103, .066], .79 * smooth(.034, .011, orbit) * smooth(.045, .078, dz))
            c = mix(c, [.246, .199, .171], .80 * ear)
            c = mix(c, [.818, .539, .513], inside)
            ao = bake_ao(grid, lo, step, m)
            c *= (1 - .69 * ao)[:, None]
        elif fox:
            # Japanese Red Fox coat: vibrant russet-orange body, deeper dorsal ridge,
            # cream belly/bib/cheeks/lower jaw, signature dark stockings on lower legs & dark ear backs.
            h = .446
            c = np.tile([.78, .355, .122], (len(x), 1))
            dorsal = smooth(.42, .58, y) * smooth(.28, .04, z) * smooth(.11, .02, ax)
            c = mix(c, [.55, .22, .072], .48 * dorsal)
            cream = np.array([.935, .875, .78])
            ventral = smooth(h - .055, h - .145, y) * smooth(.26, .15, np.abs(z)) * smooth(.095, .045, ax)
            bib = smooth(.18, .32, z) * smooth(-.018, -.095, dy) * smooth(.11, .045, ax)
            cheek = smooth(-.015, -.068, dy) * smooth(-.02, .08, dz) * smooth(.11, .045, ax)
            jaw = smooth(.04, .18, dz) * smooth(-.052, -.095, dy)
            c = mix(c, cream, np.maximum.reduce([ventral, bib, cheek, jaw]))
            # Signature dark fox "stockings" on slender lower limbs (below carpus/hock)
            stockings = smooth(.175, .095, y) * smooth(.10, .18, np.abs(z))
            c = mix(c, [.19, .135, .105], .82 * stockings)
            # Subtle pale toe accents
            c = mix(c, cream, .22 * smooth(.038, .012, y) * smooth(.12, .20, np.abs(z)))
            # Dark eye orbit and vulpine tear stripe
            orbit = np.hypot(ax - .044, dy - .002)
            c = mix(c, [.20, .13, .09], .80 * smooth(.030, .012, orbit) * smooth(.045, .085, dz))
            # Tall fox ears: dark brown-black backs, warm cream inner tufts
            ear_mask = smooth(.062, .115, dy)
            ear_back = ear_mask * smooth(.012, -.018, dz)
            ear_inner = ear_mask * smooth(-.012, .018, dz) * bell((ax - .086) / .034)
            c = mix(c, [.18, .12, .095], .86 * ear_back)
            c = mix(c, cream, .72 * ear_inner)
            ao = bake_ao(grid, lo, step, m)
            c *= (1 - .62 * ao)[:, None]
        else:
            # Japanese Hare natural agouti coat: warm tawny brown, darker dorsal saddle,
            # cream underbelly & inner legs, pale eye-ring, pinkish inner pinna, and dark ear tips.
            base_fur = np.tile([.535, .418, .295], (len(x), 1))
            dorsal = smooth(.32, .48, y) * smooth(.26, .05, z) * smooth(.12, .02, ax)
            c = mix(base_fur, [.355, .265, .185], .52 * dorsal)
            cream = np.array([.905, .845, .745])
            belly = smooth(.28, .18, y) * smooth(.22, .08, np.abs(z + 0.04)) * smooth(.11, .04, ax)
            throat = smooth(.16, .27, z) * smooth(-.02, -.085, dy) * smooth(.085, .035, ax)
            paw_cream = smooth(.065, .018, y) * 0.55
            c = mix(c, cream, np.maximum.reduce([belly, throat, paw_cream]))
            # Pale eye-ring and dark orbit rim
            eye_dist = np.hypot(ax - .050, dy - .004)
            eye_ring = bell((eye_dist - .028) / .012) * smooth(.035, .075, dz)
            c = mix(c, cream, .65 * eye_ring)
            c = mix(c, [.24, .17, .12], .72 * smooth(.022, .011, eye_dist) * smooth(.040, .075, dz))
            # Ears: warm buff outer, pinkish inner hollow, signature dark brown-black tips
            ear_mask = smooth(.055, .105, dy)
            ear_tip = smooth(.245, .315, dy) * ear_mask
            ear_inner = ear_mask * smooth(-.09, -.01, dz) * smooth(.02, .06, ax) * (1.0 - ear_tip)
            c = mix(c, [.68, .50, .40], .42 * ear_inner)
            c = mix(c, [.18, .14, .11], .82 * ear_tip)
            ao = bake_ao(grid, lo, step, m)
            c *= (1 - .58 * ao)[:, None]

        joints_u8, weights_u8 = compute_skin_weights(m, bones, primitives, head, kind, smooth_iters)
        export(kind + level, m, c, 15)
        export_rig(kind + level, bones, joints_u8, weights_u8)
        print(kind, level, len(m.vertices), m.bounds)


def make_legacy(kind):
    lo = np.array([-.192, -.04, -.44])
    cat = kind == 'cat'
    hare = kind == 'hare'
    fox = kind == 'fox'
    dog = kind == 'dog'
    slim = cat or fox
    h = .344 if cat else .347 if hare else .422
    head = np.array([0, h + (.146 if cat else .177), .352 if not hare else .245])
    companion = dog or cat
    step = .0028 if companion else .004
    grid = np.ones(tuple(np.ceil((np.array([.192, 1.08, .78]) - lo) / step).astype(int)), np.float32)

    def muscle(center, size, k=.019, angle=0, roll=0, subtract=False):
        center = np.asarray(center)
        d = max(size) + k
        low = np.maximum(0, np.floor((center - lo - d) / step).astype(int))
        high = np.minimum(grid.shape, np.ceil((center - lo + d) / step).astype(int))
        slices = tuple(slice(a, b) for a, b in zip(low, high))
        x, y, z = np.ogrid[slices]
        x = x * step + lo[0] - center[0]
        y = y * step + lo[1] - center[1]
        z = z * step + lo[2] - center[2]
        if angle:
            y, z = y * np.cos(angle) - z * np.sin(angle), y * np.sin(angle) + z * np.cos(angle)
        if roll:
            x, y = x * np.cos(roll) - y * np.sin(roll), x * np.sin(roll) + y * np.cos(roll)
        field = (np.sqrt((x / size[0]) ** 2 + (y / size[1]) ** 2 + (z / size[2]) ** 2) - 1) * min(size)
        old = grid[slices]
        if subtract:
            old = -old
        soft = np.maximum(0, k - np.abs(field - old)) / k
        grid[slices] = (np.minimum(old, field) - soft ** 2 * k * .25) * (-1 if subtract else 1)

    width = .101 if slim else .124
    muscle((0, h, -.224), (width, .149, .148), .049)
    muscle((0, h + .009, -.063), (width * .86, .127, .243), .061)
    muscle((0, h - .012, .127), (width, .166, .211), .056, .06)
    if companion:
        muscle((0, h + .068, .221), (width * .88, .17, .108), .058, .48)
        muscle((0, h + .06, .253), (width * .77, .137, .122), .055)
    else:
        muscle((0, h + .087, .239), (width * .81, .197, .103), .055, .54)
        muscle((0, h + .096, .286), (width * .82, .132, .139), .036)
    if hare:
        muscle((0, h, -.092), (.156, .206, .27), .06)

    def face(x, y, z, size, *args, **kwargs):
        muscle(head + [x, y, z], size, *args, **kwargs)

    if companion:
        face(0, .024, -.006, (.112, .106, .111) if cat else (.112, .108, .114), .037)
        face(0, -.036, .012, (.105, .071, .077) if cat else (.108, .082, .083), .035)
        if cat:
            face(0, -.019, .087, (.028, .053, .043), .014, -.29)
            face(0, -.091, .074, (.043, .026, .049), .014, -.08)
        else:
            face(0, -.039, .12, (.045, .035, .082), .019, -.205)
            face(0, -.058, .117, (.057, .038, .084), .026, -.16)
            face(0, -.093, .116, (.046, .026, .076), .012, -.15)
    else:
        face(0, .019, -.019, (.107, .114, .123), .032)
        face(0, -.037, .027, (.104, .083, .092), .031)
        nose = .121 if hare else .238
        face(0, -.055, nose * .52, (.052, .048, nose * .48), .023, -.16)
        face(0, -.089, nose * .53, (.052, .026, nose * .41), .017, -.17)

    for s in [-1, 1]:
        if companion:
            face(s * .060, -.031, .047, (.052 if cat else .055, .049, .056), .031)
            face(s * .049, .017, .068, (.044, .030, .032), .027, 0, -s * .21)
            if cat:
                face(s * .022, -.061, .099, (.032, .030, .039), .008)
                face(s * .043, .001, .112, (.029, .023, .026), .013, 0, -s * .19, subtract=True)
            else:
                face(s * .026, -.057, .155, (.035, .036, .047), .013, -.11)
                face(s * .046, .000, .11, (.027, .020, .023), .012, 0, -s * .14, subtract=True)
            for j in range(17):
                u = j / 16
                x = .071 + (.042 if cat else .024) * u + .007 * np.sin(2.5 * u)
                y = .074 + (.117 if cat else .109) * u
                z = -.008 - .014 * u + .016 * np.sin(u * 2.3)
                face(s * x, y, z, (.058 - .051 * u, .034 - .022 * u, .033 - .024 * u), .006)
            face(s * (.094 if cat else .084), .130, .022, (.027, .053, .024), .004, -.13, -s * (.29 if cat else .18), subtract=True)
            face(s * .060, .101, .013, (.010, .035, .011), .006, -.14, -s * .19)
        else:
            face(s * .028, -.066, nose - .038, (.037, .034, .042), .012)
            face(s * .054, .018, .077, (.049, .035, .039), .013)
            face(s * .047, -.002, .101, (.022, .016, .023), .006, subtract=True)
            if hare:
                face(s * .077, .141, -.017, (.046, .209, .035), .015, -.14, -s * .28)
            else:
                for i in range(9):
                    u = i / 8
                    face(s * (.069 + .04 * u), .078 + .119 * u, -.014 - .02 * u, (.059 - .053 * u, .039 - .03 * u, .039 - .033 * u), .008)
            face(s * .09, .16, .014, (.033, .19 if hare else .082, .025), .008, -.14, -s * .28, subtract=True)

        x = s * (.073 if slim else .087)
        if companion:
            muscle((x, h - .014, .191), (.048, .148, .079), .037, -.224)
            muscle((x, h - .104, .166), (.041, .088, .047), .025, -.39)
            muscle((x, h * .45, .192), (.031, h * .31, .036), .019, .18)
            muscle((x, .099, .212), (.025, .079, .027), .011, .14)
            muscle((x, h - .039, -.209), (.058, .158, .088), .037, .315)
            stifle = 0.646 * h
            hock = 0.32 * h
            muscle((x, stifle, -.178), (.043, .070, .056), .026, -.45)
            angle = -np.arctan2(.109, stifle - hock)
            mid = (stifle + hock) / 2
            length = .5 * np.hypot(.109, stifle - hock)
            muscle((x, mid, -.232), (.034, length + .039, .039), .017, angle)
            muscle((x, hock, -.284), (.029, .046, .033), .013, -.27)
            muscle((x, (hock + .04) / 2, -.277), (.024, (hock - .04) / 2 + .032, .026), .012, .152)
        else:
            muscle((x, h - .016, .191), (.048, .148, .079), .037, .24)
            muscle((x, h - .104, .166), (.042, .093, .048), .023, -.39)
            muscle((x, h * .45, .192), (.032, h * .31, .036), .017, -.185)
            muscle((x, .099, .212), (.024, .079, .025), .011, .14)
            muscle((x, h - .041, -.211), (.058, .158, .088), .036, -.48)
            muscle((x, h - .14, -.177), (.046, .103, .054), .018, .36)
            muscle((x, h * .464, -.238), (.033, .105, .037), .016, .69)
            muscle((x, .102, -.288), (.025, .101, .028), .012, -.11)
        for z in [.236, -.263]:
            muscle((x, .04, z), (.039, .034, .06), .012)
            for j in [-1, 0, 1]:
                muscle((x + j * .021, .022, z + .036 - .01 * abs(j)), (.017, .021, .032), .004)

    v, f, _, _ = marching_cubes(grid, 0)
    mesh = trimesh.Trimesh(v * step + lo, f)
    mesh = max(mesh.split(only_watertight=False), key=lambda m: len(m.faces))
    mesh.fix_normals()
    for level, count in [('Near', 35500 if companion else 30000), ('Far', 2600 if companion else 2200)]:
        m = mesh.simplify_quadric_decimation(face_count=count)
        if companion:
            m = max(m.split(only_watertight=False), key=lambda part: len(part.faces))
            m.fix_normals()
            if not (m.is_watertight and m.is_winding_consistent):
                raise ValueError("invalid coat topology")
        x, y, z = m.vertices.T
        ax = abs(x)
        dx, dy, dz = (m.vertices - head).T
        ventral = smooth(h - .061, h - .142, y) * smooth(.255, .17, abs(z)) * smooth(.104, .065, ax)
        if not companion:
            c = np.tile([.77, .343, .118] if fox else [.54, .446, .339], (len(x), 1))
            c *= (1 - .21 * smooth(h, h + .16, y) * (z < .215))[:, None]
            cream = np.array([.926, .851, .729])
            bib = smooth(.21, .31, z) * smooth(-.018, -.09, dy)
            cheek = smooth(-.02, -.062, dy) * smooth(.239, .455, z) * smooth(.082, .047, abs(dx))
            c = mix(c, cream, np.maximum.reduce([ventral, bib, cheek, smooth(.156, .062, y)]))
            c = mix(c, cream, .79 * np.exp(-((ax - .047) / .023) ** 2 - ((dy - .034) / .011) ** 2) * smooth(.024, .066, dz))
            c = mix(c, [.276, .181, .127], smooth(.029, .015, np.sqrt((ax - .047) ** 2 + dy ** 2)) * smooth(.045, .08, dz))
            c = mix(c, [.46, .253, .209], smooth(.095, .16, dy) * smooth(-.014, .001, dz))
        else:
            def bell(x):
                return np.exp(-x * x)
            ear = smooth(.060, .11, dy) * smooth(.029, .011, dz)
            inside = ear * smooth(-.012, .003, dz) * bell((ax - .092) / .038)
            sep = np.clip((y - h + .08) / .20, 0., 1.)
            c = np.tile([.634, .37, .178] if dog else [.509, .459, .412], (len(x), 1))
            c = mix(c, [.452, .211, .067] if dog else [.32, .269, .24], .62 * sep * smooth(.37, .07, z))
            cream = np.array([.913, .831, .72] if dog else [.879, .853, .803])
            bib = smooth(.22, .325, z) * smooth(-.025, -.101, dy) * smooth(.118, .067, ax)
            cheek = smooth(-.015, -.066, dy + .14 * (ax - .075)) * smooth(.0, .060, dz) * smooth(.15, .094, ax)
            stop = smooth(.120, .193, dz) * smooth(-.019, -.06, dy) if dog else smooth(.087, .132, dz) * smooth(-.009, -.057, dy)
            jaw = smooth(.301, .378, z) * smooth(-.044, -.096, dy)
            c = mix(c, cream, np.maximum.reduce([ventral, bib, cheek, stop, jaw, smooth(.146, .047, y)]))
            if dog:
                c = mix(c, cream, .83 * bell((ax - .053) / .019) * bell((dy - .032 - .132 * (ax - .05)) / .011) * smooth(.038, .067, dz))
            else:
                c = mix(c, cream, .74 * bell((ax - .042) / .028) * bell((dy + .011) / .029) * smooth(.045, .079, dz))
            orbit = np.hypot(ax - (.046 if dog else .043), dy + .001)
            c = mix(c, [.19, .103, .066], .79 * smooth(.034, .011, orbit) * smooth(.045, .078, dz))
            c = mix(c, [.239, .116, .067] if dog else [.246, .199, .171], .80 * ear)
            c = mix(c, [.775, .486, .315] if dog else [.818, .539, .513], inside)
            ao = bake_ao(grid, lo, step, m)
            c *= (1 - .69 * ao)[:, None]
        export(kind + level, m, c, 15)
        print(kind, level, len(m.vertices), m.bounds)


def make(kind):
    if kind in ('dog', 'cat', 'fox', 'hare'):
        make_rigged(kind)
    else:
        make_legacy(kind)


if __name__ == '__main__':
    for name in sys.argv[1:]:
        make(name)
