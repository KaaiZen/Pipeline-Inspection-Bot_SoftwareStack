#include <Servo.h>
#define PI 3.1415926535

// ================================
// SERVO CONFIGURATION
// ================================
Servo servo[6];
const int servoPins[6] = {3, 5, 6, 9, 10, 11};

// ================================
// MOTION PARAMETERS
// ================================
float amplitude = 35;
float frequency = 0.8;
const float offset = 90;

// Base phases for natural swimming
float baseLeftPhase[3]  = {0.0, 0.7, 1.4};
float baseRightPhase[3] = {PI, PI + 0.7, PI + 1.4};

// --------------------------
// TURNING ENHANCEMENTS
// --------------------------

// 1. Amplitude difference
const float outerAmp = 45; 
const float innerAmp = 15;

// 2. Body bending phase shift
float turnPhase = 0.6;

// 3. Turning frequency reducer (more stable turning)
const float turnFreqReduce = 0.6;   // 60% of normal speed during sharp turn

// Serial state
char mode = 'A';
char turnCmd = 'N';

// 3-speed mode frequencies
const float speedSlow = 0.4;
const float speedNormal = 0.8;
const float speedFast = 1.4;

// Timing
unsigned long lastUpdate = 0;
const int updateRate = 10;


// ================================
// SETUP
// ================================
void setup() {
  Serial.begin(9600);

  for (int i = 0; i < 6; i++)
    servo[i].attach(servoPins[i]);

  Serial.println("=== ADVANCED FISH TURNING ENABLED ===");
  Serial.println("Modes: A,B,C,D,E | Turns: L,R,N");
}


// ================================
// MAIN LOOP
// ================================
void loop() {

  readSerial();

  if (millis() - lastUpdate >= updateRate) {
    lastUpdate = millis();
    runMode();
  }
}


// ================================
// SERIAL COMMAND READER
// ================================
void readSerial() {

  if (!Serial.available()) return;
  char c = Serial.read();

  if (c=='A'||c=='B'||c=='C'||c=='D'||c=='E') {
    mode = c;
    turnCmd = 'N';
    Serial.print("Mode = "); Serial.println(mode);
  }

  if (c=='L'||c=='R'||c=='N') {
    turnCmd = c;
    Serial.print("Turn = "); Serial.println(turnCmd);
  }
}


// ================================
// MODE SELECTOR
// ================================
void runMode() {
  switch(mode) {
    case 'A': modeForward();      break;
    case 'B': modeAdvancedTurn(); break;
    case 'C': modeFast();         break;
    case 'D': modeGlide();        break;
    case 'E': modeThreeSpeed();   break;
  }
}


// ================================
// MODE A — NORMAL SWIM
// ================================
void modeForward() {
  amplitude = 35;
  frequency = 0.8;
  wave(amplitude, amplitude, 0, frequency);
}


// ================================
// MODE B — ADVANCED TURNING (ALL 3 EFFECTS)
// ================================
void modeAdvancedTurn() {

  float leftA = amplitude;
  float rightA = amplitude;

  float phaseShift = 0;
  float freq = 0.8;

  if (turnCmd == 'L') {
    leftA  = innerAmp;     // inner fins small
    rightA = outerAmp;     // outer fins strong
    phaseShift = -turnPhase; // bend left
    freq *= turnFreqReduce;  // slow slightly for stability
  }
  else if (turnCmd == 'R') {
    leftA  = outerAmp;
    rightA = innerAmp;
    phaseShift = +turnPhase;
    freq *= turnFreqReduce;
  }

  wave(leftA, rightA, phaseShift, freq);
}


// ================================
// MODE C — FAST SWIM
// ================================
void modeFast() {
  amplitude = 45;
  frequency = 1.4;
  wave(amplitude, amplitude, 0, frequency);
}


// ================================
// MODE D — GLIDE
// ================================
void modeGlide() {
  amplitude = 20;
  frequency = 0.35;
  wave(amplitude, amplitude, 0, frequency);
}


// ================================
// MODE E — THREE SPEEDS
// ================================
void modeThreeSpeed() {

  if (turnCmd == 'L') frequency = speedSlow;
  else if (turnCmd == 'R') frequency = speedFast;
  else frequency = speedNormal;

  amplitude = 35;

  wave(amplitude, amplitude, 0, frequency);
}


// ================================
// WAVE ENGINE (FINAL)
// ================================
void wave(float leftAmp, float rightAmp, float bendPhase, float freq) {

  float t = millis() * 0.001;

  // LEFT SIDE
  for (int i = 0; i < 3; i++) {
    float phase = baseLeftPhase[i] + bendPhase;
    float angle = leftAmp * sin(2 * PI * freq * t + phase) + offset;
    servo[i].write(angle);
  }

  // RIGHT SIDE
  for (int i = 0; i < 3; i++) {
    float phase = baseRightPhase[i] - bendPhase;
    float angle = rightAmp * sin(2 * PI * freq * t + phase) + offset;
    servo[i+3].write(angle);
  }
}