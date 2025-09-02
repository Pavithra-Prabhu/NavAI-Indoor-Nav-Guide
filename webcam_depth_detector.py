import cv2
import torch
from ultralytics import YOLO
import numpy as np

# --- MODEL LOADING ---

# Check for CUDA (GPU) availability and set the device
device = torch.device("cuda") if torch.cuda.is_available() else torch.device("cpu")
print(f"Using device: {device}")

# Load your custom-trained YOLOv8 model
yolo_model = YOLO('best.pt')

# Load a pre-trained MiDaS model for depth estimation
# MiDaS_small is faster and suitable for real-time applications
midas_model_type = "MiDaS_small"
midas = torch.hub.load("intel-isl/MiDaS", midas_model_type)
midas.to(device)
midas.eval()

# Load the appropriate transform to prepare images for MiDaS
midas_transforms = torch.hub.load("intel-isl/MiDaS", "transforms")
transform = midas_transforms.small_transform if midas_model_type == "MiDaS_small" else midas_transforms.dpt_transform

# --- WEBCAM INITIALIZATION ---
cap = cv2.VideoCapture(0)
if not cap.isOpened():
    print("Error: Could not open webcam.")
    exit()

while True:
    # Read a frame from the webcam
    success, frame = cap.read()
    if not success:
        print("Error: Could not read frame.")
        break

    # --- YOLOv8 INFERENCE ---
    # Run YOLOv8 object detection on the frame
    yolo_results = yolo_model(frame, verbose=False) # verbose=False to reduce terminal output

    # --- MiDaS INFERENCE ---
    # 1. Prepare the frame for MiDaS
    img_midas = cv2.cvtColor(frame, cv2.COLOR_BGR2RGB)
    input_batch = transform(img_midas).to(device)

    # 2. Run depth estimation
    with torch.no_grad():
        prediction = midas(input_batch)
        prediction = torch.nn.functional.interpolate(
            prediction.unsqueeze(1),
            size=img_midas.shape[:2],
            mode="bicubic",
            align_corners=False,
        ).squeeze()

    # 3. Get the depth map as a NumPy array
    depth_map = prediction.cpu().numpy()
    
    # --- COMBINE AND VISUALIZE RESULTS ---
    annotated_frame = frame.copy()

    # Loop through all detected objects by YOLO
    for box in yolo_results[0].boxes:
        # Get bounding box coordinates
        x1, y1, x2, y2 = [int(i) for i in box.xyxy[0]]
        
        # Get the center of the bounding box
        cx, cy = int((x1 + x2) / 2), int((y1 + y2) / 2)
        
        # Get the depth value at the center of the bounding box
        # Ensure coordinates are within the depth map bounds
        if 0 <= cy < depth_map.shape[0] and 0 <= cx < depth_map.shape[1]:
            object_depth = depth_map[cy, cx]
        else:
            object_depth = -1 # Default value if center is out of bounds

        # Get class name
        class_id = int(box.cls[0])
        class_name = yolo_model.names[class_id]

        # Draw bounding box on the frame
        cv2.rectangle(annotated_frame, (x1, y1), (x2, y2), (0, 255, 0), 2)
        
        # Prepare text for display (Class name and depth)
        # We format the depth to be more readable. It's a relative value.
        label_text = f"{class_name}: Depth {object_depth:.2f}"
        
        # Put text on the frame
        cv2.putText(annotated_frame, label_text, (x1, y1 - 10), 
                    cv2.FONT_HERSHEY_SIMPLEX, 0.5, (0, 255, 0), 2)
        
        # Draw a small circle at the center point where depth is measured
        cv2.circle(annotated_frame, (cx, cy), 5, (0, 0, 255), -1)


    # Display the annotated frame
    cv2.imshow("YOLOv8 + MiDaS", annotated_frame)
    
    # Break the loop if 'q' is pressed
    if cv2.waitKey(1) & 0xFF == ord("q"):
        break

# Release the webcam and close all windows
cap.release()
cv2.destroyAllWindows()