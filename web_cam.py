import cv2
import torch
from ultralytics import YOLO
import numpy as np

# --- CALIBRATION ---
# 1. Perform the calibration steps above.powes
# 2. Calculate your scale factor.
# 3. Paste the calculated factor here.
# This is an EXAMPLE value. You MUST calculate your own.
SCALE_FACTOR = 0.0001298 


# --- MODEL LOADING ---
device = torch.device("cuda") if torch.cuda.is_available() else torch.device("cpu")
print(f"Using device: {device}")

yolo_model = YOLO('best.pt')

midas_model_type = "MiDaS_small"
midas = torch.hub.load("intel-isl/MiDaS", midas_model_type)
midas.to(device)
midas.eval()

midas_transforms = torch.hub.load("intel-isl/MiDaS", "transforms")
transform = midas_transforms.small_transform

# --- WEBCAM INITIALIZATION ---
cap = cv2.VideoCapture(0)
if not cap.isOpened():
    print("Error: Could not open webcam.")
    exit()

while True:
    success, frame = cap.read()
    if not success:
        break

    # --- YOLOv8 INFERENCE ---
    yolo_results = yolo_model(frame, verbose=False)

    # --- MiDaS INFERENCE ---
    img_midas = cv2.cvtColor(frame, cv2.COLOR_BGR2RGB)
    input_batch = transform(img_midas).to(device)

    with torch.no_grad():
        prediction = midas(input_batch)
        prediction = torch.nn.functional.interpolate(
            prediction.unsqueeze(1),
            size=img_midas.shape[:2],
            mode="bicubic",
            align_corners=False,
        ).squeeze()
    depth_map = prediction.cpu().numpy()
    
    # --- COMBINE AND VISUALIZE RESULTS ---
    annotated_frame = frame.copy()

    for box in yolo_results[0].boxes:
        x1, y1, x2, y2 = [int(i) for i in box.xyxy[0]]
        cx, cy = int((x1 + x2) / 2), int((y1 + y2) / 2)
        
        if 0 <= cy < depth_map.shape[0] and 0 <= cx < depth_map.shape[1]:
            object_depth = depth_map[cy, cx]
            
            # --- CONVERT TO METERS ---
            distance_in_meters = object_depth * SCALE_FACTOR
            
            class_id = int(box.cls[0])
            class_name = yolo_model.names[class_id]

            cv2.rectangle(annotated_frame, (x1, y1), (x2, y2), (0, 255, 0), 2)
            
            # --- UPDATED LABEL TEXT ---
            label_text = f"{class_name}: {distance_in_meters:.2f}m" # Display distance in meters
            
            cv2.putText(annotated_frame, label_text, (x1, y1 - 10), 
                        cv2.FONT_HERSHEY_SIMPLEX, 0.5, (0, 255, 0), 2)
            cv2.circle(annotated_frame, (cx, cy), 5, (0, 0, 255), -1)

    cv2.imshow("YOLOv8 + MiDaS (in Meters)", annotated_frame)
    
    if cv2.waitKey(1) & 0xFF == ord("q"):
        break

cap.release()
cv2.destroyAllWindows()