import os
import numpy as np
import cv2 as cv

# -----------------------------------------
# 設定
# -----------------------------------------

# main.pyと同じカメラ番号・解像度にすること（内部パラメータは解像度ごとに異なる）
camera_index = 0
frame_width = 1920
frame_height = 1080

# チェスボードの内側の交点の数（横, 縦）。10×7マスなら(9, 6)
board_size = (10, 7)
# マス1つの一辺 [m]（印刷後に定規で測った値）
square_size = 0.015

# 計算に必要な最低枚数
min_captures = 10

output_path = os.path.join(os.path.dirname(os.path.abspath(__file__)), "camera_params.npz")

# -----------------------------------------
# エントリポイント
# -----------------------------------------

# チェスボード座標系における交点の3D座標（Z=0の平面）
board_points = np.zeros((board_size[0] * board_size[1], 3), dtype=np.float32)
board_points[:, :2] = np.mgrid[0:board_size[0], 0:board_size[1]].T.reshape(-1, 2) * square_size

subpix_criteria = (cv.TERM_CRITERIA_EPS + cv.TERM_CRITERIA_MAX_ITER, 30, 0.001)

cap = cv.VideoCapture(camera_index)
cap.set(cv.CAP_PROP_FRAME_WIDTH, frame_width)
cap.set(cv.CAP_PROP_FRAME_HEIGHT, frame_height)

object_points = []
image_points = []
image_size = None

print("SPACE: 撮影 / C: キャリブレーション実行 / ESC: 終了")

while True:
    ok, frame = cap.read()
    if not ok:
        break

    image_size = (frame.shape[1], frame.shape[0])
    gray = cv.cvtColor(frame, cv.COLOR_BGR2GRAY)

    found, corners = cv.findChessboardCorners(
        gray,
        board_size,
        cv.CALIB_CB_ADAPTIVE_THRESH + cv.CALIB_CB_NORMALIZE_IMAGE + cv.CALIB_CB_FAST_CHECK,
    )

    preview = frame.copy()
    if found:
        cv.drawChessboardCorners(preview, board_size, corners, found)

    cv.putText(
        preview,
        f"captures: {len(image_points)}  board: {'OK' if found else '--'}",
        (30, 60),
        cv.FONT_HERSHEY_SIMPLEX,
        1.5,
        (0, 255, 0) if found else (0, 0, 255),
        3,
    )
    cv.imshow("calibrate", cv.resize(preview, None, fx=0.5, fy=0.5))

    key = cv.waitKey(1)

    # 撮影
    if key == ord(" ") and found:
        corners = cv.cornerSubPix(gray, corners, (11, 11), (-1, -1), subpix_criteria)
        object_points.append(board_points)
        image_points.append(corners)
        print(f"撮影 {len(image_points)} 枚目")

    # キャリブレーション実行
    elif key in (ord("c"), ord("C")):
        if len(image_points) < min_captures:
            print(f"あと {min_captures - len(image_points)} 枚以上撮影してください")
            continue

        rms, camera_matrix, dist_coeffs, rvecs, tvecs = cv.calibrateCamera(
            object_points, image_points, image_size, None, None
        )

        print(f"再投影誤差 (RMS): {rms:.3f} px")
        print("camera_matrix:")
        print(camera_matrix)
        print("dist_coeffs:")
        print(dist_coeffs.ravel())

        np.savez(
            output_path,
            camera_matrix=camera_matrix,
            dist_coeffs=dist_coeffs,
            width=image_size[0],
            height=image_size[1],
            rms=rms,
        )
        print(f"保存しました: {output_path}")

    # ESC
    elif key == 27:
        break

cap.release()
cv.destroyAllWindows()
