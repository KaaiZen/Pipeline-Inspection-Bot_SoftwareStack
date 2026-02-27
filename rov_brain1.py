import cv2
import subprocess
import time
import signal
import sys
import serial
import threading
import numpy as np
from flask import Flask, render_template, Response, request, jsonify
from ultralytics import YOLO

app = Flask(__name__)
CAMERA_PORT = 8888
process = None
ser = None
MODEL_PATH = "best.pt"
SERIAL_PORT = '/dev/ttyACM0' # Arduino Port
BAUD_RATE = 115200

# --- SHARED DATA ---
frame_lock = threading.Lock()
current_frame = None
latest_detections = []
robot_state = { "motor_speed": 0, "temperature": 24.5, "last_detection": "Init...", "current_mode": "S" }

# --- LOAD AI ---
print("🌊 Loading AI...")
try: model = YOLO(MODEL_PATH)
except: model = YOLO("yolov8n.pt")
MARINE_CLASS_MAP = { 14:"FISH", 64:"CORAL", 0:"DIVER", 8:"VESSEL", 16:"SEAL" }

def connect_serial():
    global ser
    ports = ['/dev/ttyACM0', '/dev/ttyUSB0', '/dev/ttyACM1']
    for p in ports:
        try:
            print(f"🔌 Connecting to Arduino at {p}...")
            ser = serial.Serial(p, BAUD_RATE, timeout=0.1)
            time.sleep(2) # Wait for Arduino Reset
            print(f"✅ Arduino Connected!")
            return True
        except: continue
    print("❌ Arduino NOT FOUND. Check Cable.")
    return False

def send_char(char):
    if ser and ser.is_open:
        try: ser.write(char.encode('utf-8'))
        except: print("❌ Serial Error")

# --- CAMERA ---
def start_camera_hardware():
    global process
    subprocess.run(["pkill", "rpicam-vid"])
    time.sleep(1)
    cmd = [
        "/usr/local/bin/rpicam-vid", "-t", "0", "--inline", "--listen",
        "-o", f"tcp://0.0.0.0:{CAMERA_PORT}", 
        "--width", "640", "--height", "480", "--framerate", "30",
        "--nopreview", "--codec", "mjpeg", "--awb", "auto"
    ]
    try:
        process = subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        time.sleep(2)
        return True
    except: return False

# --- AI WORKER ---
def ai_worker():
    global latest_detections, current_frame
    while True:
        frame = None
        with frame_lock:
            if current_frame is not None: frame = current_frame.copy()
        
        if frame is None:
            time.sleep(0.1); continue
            
        results = model(frame, conf=0.25, verbose=False, imgsz=320)
        new_dets = []
        det_text = "Scanning..."
        
        for r in results:
            boxes = r.boxes
            for box in boxes:
                x1, y1, x2, y2 = map(int, box.xyxy[0])
                cls = int(box.cls[0])
                conf = float(box.conf[0])
                label = MARINE_CLASS_MAP.get(cls, model.names[cls])
                new_dets.append((x1, y1, x2, y2, label, conf))
                det_text = f"{label} ({conf:.2f})"
        
        latest_detections = new_dets
        robot_state["last_detection"] = det_text
        time.sleep(0.01)

# --- VIDEO GENERATOR ---
def generate_frames():
    global current_frame
    stream_url = f"tcp://127.0.0.1:{CAMERA_PORT}"
    cap = cv2.VideoCapture(stream_url)
    while not cap.isOpened():
        time.sleep(1); cap.open(stream_url)

    while True:
        success, frame = cap.read()
        if not success:
            cap.release(); time.sleep(0.5); cap.open(stream_url); continue

        with frame_lock:
            current_frame = frame

        for (x1, y1, x2, y2, label, conf) in latest_detections:
            color = (0, 255, 0)
            if label in ["FISH", "CORAL", "DIVER"]: color = (0, 255, 255)
            cv2.rectangle(frame, (x1, y1), (x2, y2), color, 2)
            cv2.putText(frame, f"{label}", (x1, y1-5), cv2.FONT_HERSHEY_SIMPLEX, 0.5, color, 2)

        ret, buffer = cv2.imencode('.jpg', frame)
        if ret: yield (b'--frame\r\nContent-Type: image/jpeg\r\n\r\n' + buffer.tobytes() + b'\r\n')

# --- MOTOR CONTROL LOOP ---
def motor_control_loop():
    last_sent = 'X'
    while True:
        speed = robot_state["motor_speed"]
        target = 'S'
        
        if speed > 60: target = 'C'  # Fast
        elif speed > 0: target = 'A' # Normal
        
        if target != last_sent or int(time.time()) % 1 == 0:
            send_char(target)
            last_sent = target
            
        time.sleep(0.1)

# --- ROUTES ---
@app.route('/')
def index(): return render_template('index.html')
@app.route('/video_feed')
def video_feed(): return Response(generate_frames(), mimetype='multipart/x-mixed-replace; boundary=frame')
@app.route('/api/status')
def get_status(): return jsonify(robot_state)
@app.route('/api/control', methods=['POST'])
def control():
    speed = request.json.get('speed', 0)
    robot_state["motor_speed"] = speed
    return jsonify({"status": "ok"})
@app.route('/api/mode', methods=['POST'])
def set_mode():
    mode = request.json.get('mode', 'A')
    send_char(mode)
    return jsonify({"status": "ok"})

def cleanup(signum, frame):
    if ser: ser.close()
    if process: process.terminate()
    sys.exit(0)

if __name__ == '__main__':
    signal.signal(signal.SIGINT, cleanup)
    connect_serial()
    
    if start_camera_hardware():
        threading.Thread(target=ai_worker, daemon=True).start()
        threading.Thread(target=motor_control_loop, daemon=True).start()
        print("🚀 ROV Brain Online")
        app.run(host='0.0.0.0', port=5000, threaded=True)