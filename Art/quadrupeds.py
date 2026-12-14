"""Implicit anatomy, in metres in the quadruped's bind space. Exports watertight meshes and rigs."""
import numpy as np, trimesh, sys
from scipy import sparse
from scipy.ndimage import map_coordinates
from skimage.measure import marching_cubes
from common import export, export_rig, smooth, mix
from wildcoat import form as wildcoat_form, pigment as wildcoat_pigment, hind_foot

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
        # Japanese Hare (Lepus brachyurus) landmarks matched to Art/wildcoat.py (adult scale = 0.55).
        # Head origin matches Orbit.swift / Anatomy.swift (0, 0.524, 0.306).
        head = np.array([0.0, 0.524, 0.306])
        def side_pair(sign):
            s = float(sign)
            return dict(
                ear=(head + [s * 0.042, 0.068, -0.046], head + [s * 0.095, 0.250, -0.129], 0.024),
                scap=([s * 0.062, 0.360, 0.122], [s * 0.070, 0.268, 0.154], 0.036),
                hum=([s * 0.070, 0.268, 0.154], [s * 0.070, 0.175, 0.148], 0.030),
                rad=([s * 0.070, 0.175, 0.148], [s * 0.070, 0.052, 0.182], 0.022),
                fpaw=([s * 0.070, 0.052, 0.182], [s * 0.070, 0.000, 0.222], 0.022),
                fem=([s * 0.103, 0.290, -0.205], [s * 0.103, 0.175, -0.128], 0.056),
                tib=([s * 0.103, 0.175, -0.128], [s * 0.103, 0.064, -0.265], 0.036),
                meta=([s * 0.103, 0.064, -0.265], [s * 0.103, 0.028, -0.140], 0.026),
                hpaw=([s * 0.103, 0.028, -0.140], [s * 0.103, 0.000, -0.075], 0.024),
            )
        L, R = side_pair(+1), side_pair(-1)
        bones = [
            ('pelvis', -1, [0.0, 0.295, -0.190], [0.0, 0.312, -0.055], 0.120),
            ('lumbar', B_PELVIS, [0.0, 0.312, -0.055], [0.0, 0.304, 0.110], 0.114),
            ('thorax', B_LUMBAR, [0.0, 0.304, 0.110], [0.0, 0.365, 0.180], 0.104),
            ('neckLower', B_THORAX, [0.0, 0.365, 0.180], [0.0, 0.435, 0.245], 0.082),
            ('neckUpper', B_NECK_LO, [0.0, 0.435, 0.245], head.tolist(), 0.078),
            ('head', B_NECK_HI, head.tolist(), (head + [0.0, -0.047, 0.158]).tolist(), 0.088),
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
            ('tail0', B_PELVIS, [0.0, 0.261, -0.343], [0.0, 0.285, -0.382], 0.044),
            ('tail1', B_TAIL0, [0.0, 0.285, -0.382], [0.0, 0.308, -0.422], 0.040),
            ('tail2', B_TAIL1, [0.0, 0.308, -0.422], [0.0, 0.322, -0.445], 0.030),
            ('tail3', B_TAIL2, [0.0, 0.322, -0.445], [0.0, 0.332, -0.462], 0.016),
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
        # Honshu Red Fox (Vulpes vulpes japonica) landmarks matched to Art/wildcoat.py (adult scale = 0.715).
        # Head origin matches Orbit.swift / Anatomy.swift (0, 0.599, 0.352).
        head = np.array([0.0, 0.599, 0.352])
        def side_pair(sign):
            s = float(sign)
            return dict(
                ear=(head + [s * 0.073, 0.057, -0.022], head + [s * 0.095, 0.215, -0.040], 0.022),
                scap=([s * 0.064, 0.485, 0.146], [s * 0.073, 0.385, 0.184], 0.038),
                hum=([s * 0.073, 0.385, 0.184], [s * 0.073, 0.275, 0.152], 0.030),
                rad=([s * 0.073, 0.275, 0.152], [s * 0.073, 0.082, 0.195], 0.022),
                fpaw=([s * 0.073, 0.082, 0.195], [s * 0.073, 0.000, 0.233], 0.020),
                fem=([s * 0.073, 0.422, -0.228], [s * 0.073, 0.288, -0.160], 0.046),
                tib=([s * 0.073, 0.288, -0.160], [s * 0.073, 0.147, -0.299], 0.028),
                meta=([s * 0.073, 0.147, -0.299], [s * 0.073, 0.042, -0.274], 0.020),
                hpaw=([s * 0.073, 0.042, -0.274], [s * 0.073, 0.000, -0.236], 0.020),
            )
        L, R = side_pair(+1), side_pair(-1)
        bones = [
            ('pelvis', -1, [0.0, 0.428, -0.229], [0.0, 0.450, -0.075], 0.096),
            ('lumbar', B_PELVIS, [0.0, 0.450, -0.075], [0.0, 0.422, 0.095], 0.090),
            ('thorax', B_LUMBAR, [0.0, 0.422, 0.095], [0.0, 0.465, 0.205], 0.106),
            ('neckLower', B_THORAX, [0.0, 0.465, 0.205], [0.0, 0.530, 0.285], 0.084),
            ('neckUpper', B_NECK_LO, [0.0, 0.530, 0.285], head.tolist(), 0.076),
            ('head', B_NECK_HI, head.tolist(), (head + [0.0, -0.061, 0.214]).tolist(), 0.088),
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
            ('tail0', B_PELVIS, [0.0, 0.422, -0.289], [0.0, 0.308, -0.455], 0.056),
            ('tail1', B_TAIL0, [0.0, 0.308, -0.455], [0.0, 0.209, -0.621], 0.068),
            ('tail2', B_TAIL1, [0.0, 0.209, -0.621], [0.0, 0.128, -0.787], 0.064),
            ('tail3', B_TAIL2, [0.0, 0.128, -0.787], [0.0, 0.065, -0.953], 0.036),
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

    if kind == 'hare':
        # Never bind an island under the haunch to the thigh above it.
        # Derive membership from connectivity so --rig-only also works
        # after a vertex reorder or simplification.
        count, labels = sparse.csgraph.connected_components(A, directed=False)
        if count == 3:
            body = labels == np.argmax(np.bincount(labels))
            for s, tib, meta, paw in ((1,B_TIB_L,B_META_L,B_HPAW_L),(-1,B_TIB_R,B_META_R,B_HPAW_R)):
                side = (x*s>0) & ~body
                assert np.any(side) and np.max(pts[side,1])<.12
                W[body,tib] += W[body,meta]+W[body,paw]
                W[body,meta] = W[body,paw] = 0
                progress = smooth(-.168,-.104,pts[side,2])
                W[side,:] = 0
                W[side,meta] = 1-progress
                W[side,paw] = progress

    # The two medial digits can approach the midline, but they belong
    # to the pad. Pin the underside and feather the correction up toward
    # the carpus so a flexing chest cannot pull the toes through the soil.
    for paw in (B_FPAW_L, B_FPAW_R, B_HPAW_L, B_HPAW_R):
        front = paw in (B_FPAW_L, B_FPAW_R)
        if kind == 'hare' and not front: continue
        sign = 1 if paw in (B_FPAW_L, B_HPAW_L) else -1
        region = (x*sign > 0) & (pts[:,2] * (1 if front else -1) > .08)
        blend = smooth(.066 if front else .037,.022 if front else .012,pts[region,1])
        W[region] *= (1-blend[:,None])
        W[region,paw] += blend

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


def wildcoat_primitives(kind, bones, head):
    """Bone-tagged anatomical primitives matching Art/wildcoat.py for skin weight computation."""
    prims = []
    lapine = kind == 'hare'
    bone_map = {b[0]: (np.array(b[2], dtype=np.float32), np.array(b[3], dtype=np.float32)) for b in bones}

    def m(bone, center, size, angle=0.0, roll=0.0):
        prims.append((bone, 'muscle', np.asarray(center, dtype=np.float32), tuple(float(v) for v in size), float(angle), float(roll)))

    def f(bone, x, y, z, size, angle=0.0, roll=0.0):
        m(bone, head + np.array([x, y, z], dtype=np.float32), size, angle, roll)

    def c(bone, a, bpt, r0, r1, aspect=(1.0, 1.0)):
        prims.append((bone, 'capsule', np.asarray(a, dtype=np.float32), np.asarray(bpt, dtype=np.float32),
                      float(r0), float(r1), tuple(float(v) for v in aspect)))

    if lapine:
        m(B_PELVIS, (0, .287, -.173), (.145, .209, .214), .16)
        m(B_LUMBAR, (0, .312, -.008), (.127, .169, .233), -.13)
        m(B_THORAX, (0, .30, .131), (.121, .174, .17), .046)
        m(B_NECK_LO, (0, .385, .188), (.098, .164, .104), -.53)
        m(B_NECK_LO, (0, .332, .236), (.083, .095, .064))
        m(B_NECK_HI, (0, .424, .247), (.091, .112, .111))
        f(B_HEAD, 0, .009, -.012, (.093, .098, .114))
        f(B_HEAD, 0, -.032, .042, (.092, .069, .09), .34)
        f(B_HEAD, 0, -.035, .091, (.051, .044, .067), .397)
        f(B_HEAD, 0, -.079, .091, (.042, .027, .042))
        for s, tag in ((1, 'L'), (-1, 'R')):
            ear_b = B_EAR_L if s > 0 else B_EAR_R
            f(B_HEAD, .061 * s, -.042, .034, (.037, .051, .053))
            f(B_HEAD, .025 * s, -.063, .118, (.032, .032, .041))
            f(B_HEAD, .061 * s, .034, .051, (.031, .023, .035), 0, -s * .21)
            for j in range(19):
                t = j / 18
                wide = np.sqrt(max(.01, 1 - ((t - .48) / .56) ** 2))
                x = s * (.041 + .054 * t)
                y = .067 + (.183 + .009 * s) * t
                z = -.046 - (.083 + .015 * s) * t + .013 * np.sin(t * 2.7)
                f(B_HEAD if t < 0.10 else ear_b, x, y, z, (.037 * wide, .027 - .008 * t, .017 * wide + .003), .44, -.29 * s)
            b_scap, b_hum, b_rad, b_fpaw = (B_SCAP_L, B_HUM_L, B_RAD_L, B_FPAW_L) if s > 0 else (B_SCAP_R, B_HUM_R, B_RAD_R, B_FPAW_R)
            b_fem, b_tib, b_meta, b_hpaw = (B_FEM_L, B_TIB_L, B_META_L, B_HPAW_L) if s > 0 else (B_FEM_R, B_TIB_R, B_META_R, B_HPAW_R)
            c(b_scap, *bone_map[f'scapula{tag}'], .034, .036, (0.85, 1.20))
            c(b_hum, *bone_map[f'humerus{tag}'], .032, .026, (0.90, 1.10))
            c(b_rad, *bone_map[f'radius{tag}'], .024, .018, (0.92, 1.08))
            c(b_fpaw, *bone_map[f'frontPaw{tag}'], .020, .022)
            x = s * .070
            m(b_fpaw, (x, .036, .208), (.032, .029, .063))
            for j in (-1, 0, 1):
                m(b_fpaw, (x + j * .017, .019, .25 - .009 * abs(j)), (.014, .018, .035))
            b = s * .103
            m(b_fem, (b, .227, -.185), (.064, .174, .144), .54)
            c(b_fem, *bone_map[f'femur{tag}'], .056, .042, (0.85, 1.30))
            m(b_tib, (b, .132, -.153), (.054, .106, .096), -.79)
            m(b_tib, (b, .085, -.249), (.036, .052, .106), .45)
            c(b_tib, *bone_map[f'tibia{tag}'], .042, .026, (0.88, 1.15))
            m(b_meta, (b, .041, -.206), (.033, .037, .114), .03)
            m(b_meta, (b, .029, -.121), (.039, .027, .084))
            c(b_meta, *bone_map[f'metatarsus{tag}'], .026, .024)
            c(b_hpaw, *bone_map[f'hindPaw{tag}'], .024, .022)
            for j in (-1, 0, 1):
                m(b_hpaw, (b + j * .018, .018, -.061 - .007 * abs(j)), (.014, .017, .038))
    else:
        m(B_PELVIS, (0, .428, -.229), (.100, .136, .151), -.13)
        m(B_LUMBAR, (0, .456, -.069), (.091, .103, .243))
        m(B_THORAX, (0, .412, .091), (.109, .158, .214), .17)
        m(B_THORAX, (0, .456, .2), (.119, .17, .132), -.34)
        m(B_NECK_LO, (0, .504, .27), (.108, .163, .102), -.61)
        m(B_NECK_HI, (0, .56, .31), (.093, .118, .129), -.45)
        f(B_HEAD, 0, .019, -.022, (.094, .094, .113), .01)
        f(B_HEAD, 0, -.032, .023, (.093, .069, .080), .03)
        f(B_HEAD, 0, -.016, .097, (.041, .044, .09), .36)
        f(B_HEAD, 0, -.049, .128, (.04, .031, .087), .20)
        f(B_HEAD, 0, -.077, .116, (.033, .024, .078), .2)
        for s, tag in ((1, 'L'), (-1, 'R')):
            ear_b = B_EAR_L if s > 0 else B_EAR_R
            f(B_HEAD, s * .064, -.025, .016, (.041, .051, .088), -.16, -.12 * s)
            f(B_HEAD, s * .055, .021, .059, (.033, .023, .034), .2, -.41 * s)
            f(B_HEAD, s * .021, -.06, .169, (.027, .025, .046), .29)
            for j in range(18):
                t = j / 17
                f(B_HEAD if t < 0.12 else ear_b, s * (.073 + .022 * t), .057 + .158 * t, -.022 - .018 * t,
                  (.061 - .054 * t, .033 - .021 * t, .038 - .031 * t))
            f(ear_b, s * .056, .095, .006, (.014, .026, .018))
            b_scap, b_hum, b_rad, b_fpaw = (B_SCAP_L, B_HUM_L, B_RAD_L, B_FPAW_L) if s > 0 else (B_SCAP_R, B_HUM_R, B_RAD_R, B_FPAW_R)
            b_fem, b_tib, b_meta, b_hpaw = (B_FEM_L, B_TIB_L, B_META_L, B_HPAW_L) if s > 0 else (B_FEM_R, B_TIB_R, B_META_R, B_HPAW_R)
            x = s * .073
            m(b_scap, (x, .385, .178), (.047, .141, .074), -.24)
            c(b_scap, *bone_map[f'scapula{tag}'], .038, .038, (0.85, 1.22))
            m(b_hum, (x, .305, .154), (.032, .082, .039), -.34)
            c(b_hum, *bone_map[f'humerus{tag}'], .034, .026, (0.88, 1.12))
            m(b_rad, (x, .188, .175), (.024, .134, .029), .15)
            m(b_rad, (x, .071, .195), (.019, .055, .022), .06)
            c(b_rad, *bone_map[f'radius{tag}'], .024, .018, (0.90, 1.10))
            c(b_fpaw, *bone_map[f'frontPaw{tag}'], .019, .020)
            m(b_fpaw, (x, .033, .216), (.032, .028, .048), -.15)
            m(b_fem, (x, .385, -.222), (.051, .164, .092), .35)
            m(b_fem, (x, .288, -.164), (.038, .068, .059), -.45)
            c(b_fem, *bone_map[f'femur{tag}'], .046, .036, (0.85, 1.28))
            m(b_tib, (x, .226, -.223), (.029, .120, .036), -.728)
            c(b_tib, *bone_map[f'tibia{tag}'], .032, .022, (0.88, 1.14))
            m(b_meta, (x, .147, -.299), (.024, .041, .025))
            m(b_meta, (x, .086, -.287), (.020, .072, .022), .16)
            c(b_meta, *bone_map[f'metatarsus{tag}'], .020, .018)
            c(b_hpaw, *bone_map[f'hindPaw{tag}'], .019, .020)
            m(b_hpaw, (x, .033, -.26), (.032, .028, .048), -.15)
            for z, pb in ((.216, b_fpaw), (-.26, b_hpaw)):
                for j in (-1.5, -.5, .5, 1.5):
                    m(pb, (x + j * .014, .018, z + .043 - .009 * abs(j)), (.011, .017, .024))
    return prims


def load_mesh_asset(name):
    with open('Assets/' + name + '.mesh', 'rb') as f:
        hdr = np.frombuffer(f.read(8), '<u4')
        vc, ic = int(hdr[0]), int(hdr[1])
        vdata = np.frombuffer(f.read(vc * 48), '<f4').reshape(vc, 12)
        idata = np.frombuffer(f.read(ic * 4), '<u4').reshape(-1, 3)
    return trimesh.Trimesh(vertices=vdata[:, :3], faces=idata, process=False)


def rig_existing(kind):
    """Compute and export 28-bone .rig files directly for existing Assets/{kind}{Near,Far}.mesh."""
    bones, head = build_skeleton(kind)
    primitives = wildcoat_primitives(kind, bones, head)
    for level, smooth_iters in [('Near', 6), ('Far', 3)]:
        m = load_mesh_asset(kind + level)
        joints_u8, weights_u8 = compute_skin_weights(m, bones, primitives, head, kind, smooth_iters)
        export_rig(kind + level, bones, joints_u8, weights_u8)
        print('rigged', kind + level, len(m.vertices), m.bounds)


def make_rigged(kind):
    dog = kind == 'dog'
    cat = kind == 'cat'
    fox = kind == 'fox'
    hare = kind == 'hare'
    companion = dog or cat
    bones, head = build_skeleton(kind)
    bone_map = {b[0]: (np.array(b[2], dtype=np.float32), np.array(b[3], dtype=np.float32)) for b in bones}

    lo = np.array([-.20, -.04, -.46], dtype=np.float32) if companion else np.array([-.192, -.04, -.44], dtype=np.float32)
    hi = np.array([.20, 1.08, .78], dtype=np.float32) if companion else np.array([.192, 1.08, .78], dtype=np.float32)
    step = .0028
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

    else:
        wildcoat_form(kind, muscle, face)
        primitives = wildcoat_primitives(kind, bones, head)

    v, f, _, _ = marching_cubes(grid, 0)
    mesh = trimesh.Trimesh(v * step + lo, f)
    mesh = max(mesh.split(only_watertight=False), key=lambda m: len(m.faces))
    mesh.fix_normals()

    foot = hind_foot() if hare else None
    lod_spec = [('Near', 35500 if companion else 47800, 6), ('Far', 2600 if companion else 3720, 3)]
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
        else:
            h = .347 if hare else .422
            ventral = smooth(h - .061, h - .142, y) * smooth(.255, .17, np.abs(z)) * smooth(.104, .065, ax)
            c = wildcoat_pigment(kind, m, head, ventral)
            ao = bake_ao(grid, lo, step, m)
            c *= (1 - .69 * ao)[:, None]

        if hare:
            left = foot.simplify_quadric_decimation(face_count=4420 if level=='Near' else 402)
            left.fix_normals()
            if not left.is_volume: raise ValueError("open foot")
            right = left.copy().apply_transform(np.diag([-1.,1.,1.,1.]))
            zz = left.vertices[:,2]
            color = mix([.49,.348,.238],[.857,.787,.704],smooth(-.278,-.134,zz))
            color *= (.77+.23*smooth(.001,.041,left.vertices[:,1]))[:,None]
            m = trimesh.util.concatenate((m,left,right))
            c = np.concatenate((c,color,color))
            assert m.is_watertight and m.is_winding_consistent
        joints_u8, weights_u8 = compute_skin_weights(m, bones, primitives, head, kind, smooth_iters)
        export(kind + level, m, c, 15)
        export_rig(kind + level, bones, joints_u8, weights_u8)
        print(kind, level, len(m.vertices), m.bounds)


def make(kind):
    make_rigged(kind)


if __name__ == "__main__":
    args = sys.argv[1:]
    if args and args[0] == "--rig-only":
        for name in args[1:]:
            rig_existing(name)
    else:
        for name in args:
            make(name)
