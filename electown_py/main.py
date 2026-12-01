import os
import random
import pyvista as pv
import numpy as np
import cv2 as cv

# -----------------------------------------
# レイを描画する
# -----------------------------------------
def draw_ray(tablet_attitude):

    # 始点（タブレットのカメラの位置）
    tablet_pos_start = np.array(tablet_attitude[2], dtype=float)
    tablet_dir = np.array(tablet_attitude[1], dtype=float)
    # 正規化（単位ベクトル）
    tablet_dir = tablet_dir / np.linalg.norm(tablet_dir)
    # 終点
    tablet_pos_stop = tablet_pos_start + tablet_dir * 100

    # レイの描画
    ray = pv.Line(tablet_pos_start, tablet_pos_stop)
    actors.append(plotter.add_mesh(ray, color="yellow", line_width=3, opacity=0.45))

    # レイと机との交点を求める
    hit, _ = desk.ray_trace(tablet_pos_start, tablet_pos_stop, first_point=True)
    if len(hit):
        actors.append(plotter.add_mesh(
                pv.Sphere(radius=0.005, center=hit),
                style="wireframe",
                color="white",
                line_width=3
            ))
        actors.append(plotter.add_point_labels(
            [hit + np.array([-0.03, 0, -0.03])],
            [f"({hit[0]:.2f}, {hit[1]:.2f}, {hit[2]:.2f})"],
            font_size=24,
            text_color="white",
            show_points=False,
            always_visible=True,
            reset_camera=False,
        ))

def draw_obj():
    #
    # 机
    #
    global desk
    desk = pv.Plane(
        center=(0.0, 0.0, 0.0),			# 中心座標
        direction=(0.0, 0.0, 1.0),		# 上面をZ方向にする
        i_size=desk_width,
        j_size=desk_height,
        i_resolution=16,				# グリッド分割
        j_resolution=12,
    )
    plotter.add_mesh(
        desk,
        style="wireframe",
        color="white",
        line_width=3,
        opacity=0.5,
    )
    #
    # カメラ
    #
    camera_mesh = pv.Box(
        bounds=(
            camera_pos[0] - 0.025,
            camera_pos[0] + 0.025,
            camera_pos[1] - 0.02,
            camera_pos[1] + 0.02,
            camera_pos[2] - 0.015,
            camera_pos[2] + 0.015
        )
    )
    plotter.add_mesh(
        camera_mesh,
        color="red",
        opacity=0.8
    )

    # カメラの向きを示すレイ
    camera_ray = pv.Line(
        camera_pos,
        camera_pos + camera_dir * 1.0
    )
    plotter.add_mesh(
        camera_ray,
        color="red",
        line_width=3
    )

# -----------------------------------------
# エントリポイント
# -----------------------------------------

# 机の幅
desk_width = 0.78
# 机の高さ
desk_height = 0.58

# DICT_APRILTAG_36h11
dictionary = cv.aruco.getPredefinedDictionary(cv.aruco.DICT_APRILTAG_36h11)
parameters = cv.aruco.DetectorParameters()
parameters.cornerRefinementMethod = cv.aruco.CORNER_REFINE_APRILTAG
detector = cv.aruco.ArucoDetector(dictionary, parameters)

# AprilTagの黒枠の一辺 [m]
marker_length = 0.05
# タグ座標系における4隅（左上, 右上, 右下, 左下）
marker_points = np.array([
    [-marker_length/2.0,  marker_length/2.0, 0.0],
    [ marker_length/2.0,  marker_length/2.0, 0.0],
    [ marker_length/2.0, -marker_length/2.0, 0.0],
    [-marker_length/2.0, -marker_length/2.0, 0.0],
], dtype=np.float32)

# マーカー中心からタブレットのカメラまでのオフセット [m]
# マーカーを正面から見て、右が+X、上が+Y（逆方向なら符号をマイナスにする）
tablet_camera_offset_x = 0.06
tablet_camera_offset_y = 0.03
tablet_camera_offset_x = 0.11
tablet_camera_offset_y = 0.06

cap = cv.VideoCapture(0)
# 仕様の視野角はフルHD（16:9）の全画角を前提にしている
cap.set(cv.CAP_PROP_FRAME_WIDTH, 1920)
cap.set(cv.CAP_PROP_FRAME_HEIGHT, 1080)

# カメラ内部パラメータ（仕様の視野角から推定）
frame_width = cap.get(cv.CAP_PROP_FRAME_WIDTH)
frame_height = cap.get(cv.CAP_PROP_FRAME_HEIGHT)
# 視野角 約81度（対角）
camera_fov = np.radians(81.0)
focal_length = np.hypot(frame_width, frame_height) / 2.0 / np.tan(camera_fov / 2.0)
camera_matrix = np.array([
    [focal_length, 0.0, frame_width/2.0],
    [0.0, focal_length, frame_height/2.0],
    [0.0, 0.0, 1.0],
], dtype=np.float64)
dist_coeffs = np.zeros(5)

# キャリブレーション結果（calibrate.pyで作成）があれば置き換える
calib_path = os.path.join(os.path.dirname(os.path.abspath(__file__)), "camera_params.npz")
if os.path.exists(calib_path):
    calib = np.load(calib_path)
    if int(calib["width"]) == int(frame_width) and int(calib["height"]) == int(frame_height):
        camera_matrix = calib["camera_matrix"]
        dist_coeffs = calib["dist_coeffs"]
        print(f"キャリブレーション結果を使用します（再投影誤差 {float(calib['rms']):.3f} px）")
    else:
        print("キャリブレーション時と解像度が違うため、視野角からの推定値を使用します")

tablet_attitudes = [[
	(0.0, 0.0, 0.20),			# 座標（タブレット中央）
	(0.0, 0.0, -1.0),			# 向き
	(0.0, 0.0, 0.20),			# タブレットのカメラの位置
]]
# tables = []

# for i in range(10):
#     # 半径（300mm〜1000mm）
#     r = np.random.uniform(0.3, 1.0)
#     # 水平面における円の角度を求める（0〜360度）
#     theta = np.random.uniform(0, 2 * np.pi)
#     # Z軸からの傾き（cos）0〜90度
#     u = np.random.uniform(0, 1)

#     # x = r * sin * cos(theta)
#     # 三角関数の関係式 sin^2 * cos^2 = 1から
#     # sin^2 = 1 - cos^2
#     # sin = sqrt(1 - cos^2)
#     # u = cosなので、sqrt(1 - u^2)
#     # r * sqrt(1 - u^2) * cos(theta)
#     x = r * np.sqrt(1 - u * u) * np.cos(theta)
#     y = r * np.sqrt(1 - u * u) * np.sin(theta)
#     z = r * u

#     # 向きを決める
#     pos = np.array([x, y, z], dtype=float)
#     # 机の上の任意の点
#     target = np.array([
#         np.random.uniform(-desk_width/2.0, desk_width/2.0),
#         np.random.uniform(-desk_height/2.0, desk_height/2.0),
#         0.0,
#     ], dtype=float)
#     # ベクトルを求める
#     direction = target - pos
#     # 正規化（単位ベクトル）
#     direction = direction / np.linalg.norm(direction)

#     tablet_attitudes.append([
#         tuple(pos),
#         tuple(direction),
#     ])

# ウィンドウの設定
plotter = pv.Plotter(title="electown", window_size=(2560, 1440))

desk = None

camera_pos = np.array([0.0, -desk_height/2.0, 0.0], dtype=float)

# カメラの光軸の向き（真正面50cmのタグの実測値から求めた）
# 光軸はカメラ本体の正面と一致しないので、カメラを動かしたら測り直すこと
camera_yaw = np.radians(0.2)		# 右向きが正
camera_pitch = np.radians(15.0)		# 上向きが正
camera_dir = np.array([
    np.sin(camera_yaw) * np.cos(camera_pitch),
    np.cos(camera_yaw) * np.cos(camera_pitch),
    np.sin(camera_pitch),
], dtype=float)

# ワールド座標の上方向
world_up = np.array([0.0, 0.0, 1.0])
# カメラ前方とワールド座標の上方向からカメラの右方向を取得する
camera_right = np.cross(camera_dir, world_up)
camera_right /= np.linalg.norm(camera_right)

# カメラ前方と右方向からカメラの下方向を取得する
camera_down = np.cross(camera_dir, camera_right)
camera_down /= np.linalg.norm(camera_down)

# カメラ座標系 → ワールド座標系
R_camera_to_world = np.column_stack([
    camera_right,
    camera_down,
    camera_dir
])

draw_obj()



plotter.set_background((36, 77, 99))
plotter.show_axes()
plotter.view_isometric()

# カメラの設定
plotter.view_isometric(bounds=desk.bounds)
plotter.camera_set = True

plotter.add_text(
    "electown simulator",
    position=(0.02, 0.93),
    font_size=30,
    color="white",
    viewport=True,
)

plotter.show(interactive_update=True, auto_close=False)

running = True

def onEsc():
    global running
    running = False

# キーイベント
plotter.add_key_event("Escape", onEsc)

# 毎フレーム描き直すタブレットとレイのアクター
actors = []

while running:
    ok, frame = cap.read()
    if not ok:
        break

    gray = cv.cvtColor(frame, cv.COLOR_BGR2GRAY)
    corners, ids, rejected = detector.detectMarkers(gray)

    # 前フレームの描画を消去する
    for actor in actors:
        plotter.remove_actor(actor, render=False)
    actors.clear()

    tablet_attitudes.clear()

    if ids is not None:
        cv.aruco.drawDetectedMarkers(frame, corners, ids)

        for corner in corners:
            ok, rvec, tvec = cv.solvePnP(
                marker_points,
                corner.reshape(4, 2),
                camera_matrix,
                dist_coeffs,
                flags=cv.SOLVEPNP_IPPE_SQUARE,
            )
            if not ok:
                continue

            # print(np.round(tvec.ravel(), 3))

            # タグの回転（タグ座標系 → カメラ座標系）
            R_tag_to_camera, _ = cv.Rodrigues(rvec)

            # カメラ座標系 → ワールド座標系
            tag_pos = R_camera_to_world @ tvec.reshape(3) + camera_pos
            R_tag_to_world = R_camera_to_world @ R_tag_to_camera
            # タグの法線（タグ座標系のZ軸）をタブレットの向きとする
            tag_dir = R_tag_to_world[:, 2]

            # タブレットのカメラの位置（タグ座標系のオフセットをワールド座標系へ）
            tablet_camera_pos = tag_pos + R_tag_to_world @ np.array([
                tablet_camera_offset_x,
                tablet_camera_offset_y,
                0.0,
            ])

            tablet_attitudes.append([
                tuple(tag_pos),
                tuple(tag_dir),
                tuple(tablet_camera_pos),
            ])

        #################################
        # タブレット
        #################################
        for i, e in enumerate(tablet_attitudes):
            tablet = pv.Plane(
                center=e[0],
                direction=e[1],
                i_size=0.245,				# 横 245mm
                j_size=0.165,				# 縦 165mm
                i_resolution=1,
                j_resolution=1,
            )
            actors.append(plotter.add_mesh(
                tablet,
                style="wireframe",
                color="white",
                line_width=3,
                opacity=0.7,
            ))
        
        # タブレットからのレイを計算する
        for i, e in enumerate(tablet_attitudes):
            draw_ray(e)


    plotter.update()

    # カメラ画像
    cv.imshow("camera", frame)
    # waitKeyを呼ばないとOpenCVのウィンドウが更新されない
    # ESC（カメラウィンドウにフォーカスがあるとき）
    if cv.waitKey(1) == 27:
        running = False

cap.release()
cv.destroyAllWindows()
plotter.close()
