#include <Servo.h>
#define PI 3.1415926535

// --- CONFIGURATION ---
Servo servo[6];
const int servoPins[6] = {3, 5, 6, 9, 10, 11};

// Motion Config
float amplitude = 35;
float frequency = 0.8;
const float offset = 90;

// SPEED CONTROL
float speedMultiplier = 0.0; // 0.0 to 2.0

// Base Phases
float baseLeftPhase[3]  = {0.0, 0.7, 1.4};
float baseRightPhase[3] = {PI, PI + 0.7, PI + 1.4};

// Turning Params
const float outerAmp = 45; 
const float innerAmp = 15;
float turnPhase = 0.6;
const float turnFreqReduce = 0.6;

// Speed Presets
const float speedSlow = 0.4;
const float speedNormal = 0.8;
const float speedFast = 1.4;

// State
char mode = 'S';    
char turnCmd = 'N';

// Timing
unsigned long lastUpdate = 0;
const int updateRate = 20;

// Buffer
String inputString = "";
boolean stringComplete = false;

void setup() {
  Serial.begin(115200); 
  pinMode(13, OUTPUT);
  
  // Soft Start
  for (int i = 0; i < 6; i++) {
    servo[i].attach(servoPins[i]);
    servo[i].write(offset); 
    delay(200);
  }
}

// --- FIXED WAVE FUNCTION (Accepts 4 arguments) ---
void wave(float leftAmp, float rightAmp, float bendPhase, float freq) {
  // Apply Slider Multiplier
  // Slider 50% = 1.0x, Slider 100% = 2.0x
  float finalFreq = freq * speedMultiplier;
  
  if (finalFreq < 0.05) return; // Deadzone

  float t = millis() * 0.001;

  // Left
  for (int i = 0; i < 3; i++) {
    float phase = baseLeftPhase[i] + bendPhase;
    float angle = leftAmp * sin(2 * PI * finalFreq * t + phase) + offset;
    servo[i].write(constrain((int)angle, 0, 180));
  }
  // Right
  for (int i = 0; i < 3; i++) {
    float phase = baseRightPhase[i] - bendPhase;
    float angle = rightAmp * sin(2 * PI * finalFreq * t + baseRightPhase[i] - bendPhase) + offset;
    // Fix: Original code used baseRightPhase but didn't add it in the pasted block?
    // Re-adding correct phase logic based on standard CPG
    angle = rightAmp * sin(2 * PI * finalFreq * t + phase) + offset; 
    
    // Wait, let's stick EXACTLY to your original wave function logic
    // Your original code: 
    // float phase = baseRightPhase[i] - bendPhase;
    // float angle = rightAmp * sin(2 * PI * freq * t + phase) + offset;
    
    float r_phase = baseRightPhase[i] - bendPhase;
    float r_angle = rightAmp * sin(2 * PI * finalFreq * t + r_phase) + offset;
    servo[i+3].write(constrain((int)r_angle, 0, 180));
  }
}

void runMode() {
  // Global Safety: If slider is 0, STOP motors regardless of Mode
  if (speedMultiplier == 0) {
     for(int i=0; i<6; i++) servo[i].write(offset);
     return;
  }

  // YOUR ORIGINAL LOGIC BLOCKS
  switch(mode) {
    case 'A': // Normal Swim
      amplitude = 35; 
      frequency = 0.8;
      wave(amplitude, amplitude, 0, frequency);
      break;
      
    case 'B': // Advanced Turn
      {
        float leftA = amplitude;
        float rightA = amplitude;
        float phaseShift = 0;
        float freq = 0.8;

        if (turnCmd == 'L') {
          leftA = innerAmp; rightA = outerAmp;
          phaseShift = -turnPhase; freq *= turnFreqReduce;
        } else if (turnCmd == 'R') {
          leftA = outerAmp; rightA = innerAmp;
          phaseShift = turnPhase; freq *= turnFreqReduce;
        }
        else {
           // Default state if B is selected but no L/R active
           leftA = 35; rightA = 35;
        }
        wave(leftA, rightA, phaseShift, freq);
      }
      break;
      
    case 'C': // Fast Swim
      amplitude = 45; 
      frequency = 1.4;
      wave(amplitude, amplitude, 0, frequency);
      break;
      
    case 'D': // Glide
      amplitude = 20; 
      frequency = 0.35;
      wave(amplitude, amplitude, 0, frequency);
      break;
      
    case 'E': // Three Speed
      if (turnCmd == 'L') frequency = speedSlow;
      else if (turnCmd == 'R') frequency = speedFast;
      else frequency = speedNormal;
      amplitude = 35;
      wave(amplitude, amplitude, 0, frequency);
      break;
      
    case 'S': // Stop
      for(int i=0; i<6; i++) servo[i].write(offset);
      break;
  }
}

void loop() {
  while (Serial.available()) {
    char inChar = (char)Serial.read();
    if (inChar == '\n') stringComplete = true;
    else inputString += inChar;
  }

  if (stringComplete) {
    inputString.trim();
    if (inputString.length() > 0) {
      char cmd = inputString.charAt(0);
      
      // Speed Command: "S50", "S100"
      if (cmd == 'S' && inputString.length() > 1) { 
         int val = inputString.substring(1).toInt();
         
         // MAP: 50 -> 1.0x, 100 -> 2.0x
         speedMultiplier = (float)val / 50.0;
         
         // Safety Clamp (Max 2.5x speed to prevent servo burnout)
         if(speedMultiplier > 2.5) speedMultiplier = 2.5;
      }
      // Stop Command: "STP" or just "S"
      else if (cmd == 'S') {
         mode = 'S'; speedMultiplier = 0;
      }
      // Mode Commands
      else if (cmd=='A'||cmd=='B'||cmd=='C'||cmd=='D'||cmd=='E') {
         mode = cmd;
         if(cmd != 'B' && cmd != 'E') turnCmd = 'N';
      }
      // Turn Commands
      else if (cmd=='L'||cmd=='R'||cmd=='N') {
         turnCmd = cmd;
      }
      
      digitalWrite(13, !digitalRead(13));
    }
    inputString = "";
    stringComplete = false;
  }

  if (millis() - lastUpdate >= updateRate) {
    lastUpdate = millis();
    runMode();
  }
}