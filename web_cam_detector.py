import cv2
from ultralytics import YOLO

# Load your custom-trained YOLOv8 model
# Make sure 'best.pt' is in the same folder as this script
model = YOLO('best.pt')

# Initialize the webcam
# 0 is usually the default webcam. If you have multiple, you might need to use 1, 2, etc.
cap = cv2.VideoCapture(0)

# Check if the webcam opened successfully
if not cap.isOpened():
    print("Error: Could not open webcam.")
    exit()

# Loop through the video frames
while True:
    # Read a frame from the webcam
    success, frame = cap.read()

    if success:
        # Run YOLOv8 inference on the frame
        # Using stream=True is more efficient for video feeds
        results = model(frame, stream=True)

        # Visualize the results on the frame
        # The .plot() method draws the bounding boxes and labels
        for r in results:
            annotated_frame = r.plot()

            # Display the annotated frame
            cv2.imshow("YOLOv8 Webcam Detection", annotated_frame)

        # Break the loop if 'q' is pressed
        if cv2.waitKey(1) & 0xFF == ord("q"):
            break
    else:
        # Break the loop if the end of the video is reached
        break

# Release the webcam and close the display window
cap.release()
cv2.destroyAllWindows()