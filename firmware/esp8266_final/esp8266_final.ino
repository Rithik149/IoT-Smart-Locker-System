#include <ESP8266WiFi.h>
#include <ESP8266HTTPClient.h>
#include <WiFiClient.h>
#include <WiFiUdp.h>
#include <SPI.h>
#include <MFRC522.h>

/* ===================== CONFIGURATION ===================== */
const char* ssid = "YOUR_WIFI_SSID";     // <--- WIFI NAME
const char* password = "YOUR_WIFI_PASSWORD"; // <---WIFI PASSWORD

// Pin Setup
#define SS_PIN     D8   // SDA
#define RST_PIN    D3   // RST
#define RELAY_PIN  D2   // Relay Input
#define LED_PIN    LED_BUILTIN

/* ===================== GLOBALS ===================== */
MFRC522 rfid(SS_PIN, RST_PIN);
WiFiUDP udp;
String serverRunUrl = ""; // Will be populated by UDP Discovery
unsigned int localPort = 3001; // UDP Port
bool serverFound = false;

// Lock Logic
bool lockOpen = false; // false = Locked (HIG), true = Unlocked (LOW)

// Timing
unsigned long lastPollTime = 0;
const unsigned long pollInterval = 2000; // Poll server every 2s

/* ===================================================== */

void setup() {
  Serial.begin(115200);
  delay(100); // Wait for Serial

  // 1. Hardware Init
  pinMode(RELAY_PIN, OUTPUT);
  digitalWrite(RELAY_PIN, HIGH); // Start LOCKED (HIGH = OFF usually)
  pinMode(LED_PIN, OUTPUT);
  digitalWrite(LED_PIN, HIGH); // LED OFF (Active LOW usually)

  SPI.begin();
  rfid.PCD_Init();
  delay(100);
  
  // Power Fixes
  rfid.PCD_Reset(); // Hard reset
  rfid.PCD_Init();  // Re-init
  rfid.PCD_SetAntennaGain(rfid.RxGain_max); // Max sensitivity
  
  Serial.print("Reader Version: 0x");
  rfid.PCD_DumpVersionToSerial(); // This prints the hex version to Serial

  Serial.println("\n\n=================================");
  Serial.println(" SMART LOCKER SYSTEM LOADING... ");
  Serial.println("=================================");

  // 2. WiFi Connection
  WiFi.begin(ssid, password);
  Serial.print("Connecting to WiFi");
  while (WiFi.status() != WL_CONNECTED) {
    delay(500);
    Serial.print(".");
  }
  Serial.println("\nWiFi Connected! IP: " + WiFi.localIP().toString());

  // 3. Start UDP for Discovery
  udp.begin(localPort);
  Serial.println("Listening for Server Discovery on UDP 3001...");
}

/* ===================================================== */

void loop() {
  // Ensure WiFi is connected
  if (WiFi.status() != WL_CONNECTED) {
    Serial.println("WiFi Lost! Reconnecting...");
    WiFi.reconnect();
    delay(1000);
    return;
  }

  // 1. Locate Server (UDP Discovery)
  if (!serverFound) {
    discoverServer();
    blinkLED(50, 2); // Fast blink searching
    return; // Don't proceed until server found
  }

  // 2. Handle NFC (if card present)
  handleNFC();

  // 3. Poll Server for Remote Commands (Every X seconds)
  if (millis() - lastPollTime > pollInterval) {
    // Periodic Reader Re-Init (Fix for "Stuck" Reader)
    rfid.PCD_Init(); 
    byte v = rfid.PCD_ReadRegister(rfid.VersionReg);
    Serial.print("[Heartbeat] Polling Server... (Reader Ver: 0x");
    Serial.print(v, HEX);
    Serial.println(")");
    
    pollServer();
    lastPollTime = millis();
  }
}

/* ===================================================== */
/* ===================== LOGIC ======================== */

void discoverServer() {
  // Listen for broadcast from server (Server sends to 255.255.255.255:3001)
  // Wait, our protocol:
  // Frontend sends "DISCOVER...", Backend replies "SMART...".
  // ESP can act like Frontend! send "DISCOVER..." and wait.
  
  static unsigned long lastBroadcast = 0;
  if (millis() - lastBroadcast > 3000) {
    // Send Broadcast
    udp.beginPacket("255.255.255.255", 3001);
    udp.write("DISCOVER_SMART_LOCKER");
    udp.endPacket();
    Serial.println("Sent Discovery Packet...");
    lastBroadcast = millis();
  }

  int packetSize = udp.parsePacket();
  if (packetSize) {
    char packetBuffer[255];
    int len = udp.read(packetBuffer, 255);
    if (len > 0) packetBuffer[len] = 0;
    
    String msg = String(packetBuffer);
    if (msg == "SMART_LOCKER_HERE") {
      String ip = udp.remoteIP().toString();
      serverRunUrl = "http://" + ip + ":3000/api/locker";
      serverFound = true;
      Serial.println("\n>>> SERVER FOUND! URL: " + serverRunUrl);
      blinkLED(500, 3); // 3 Long blinks Success
    }
  }
}

void handleNFC() {
  if (!rfid.PICC_IsNewCardPresent()) return;
  if (!rfid.PICC_ReadCardSerial()) return;

  Serial.println(">>> CARD DETECTED!");
  blinkLED(100, 1);

  // Read UID
  String nfcId = "";
  for (byte i = 0; i < rfid.uid.size; i++) {
    nfcId += String(rfid.uid.uidByte[i] < 0x10 ? "0" : "");
    nfcId += String(rfid.uid.uidByte[i], HEX);
  }
  nfcId.toUpperCase();
  Serial.println("UID: " + nfcId);

  // Check with Server
  if (validateCard(nfcId)) {
    Serial.println("Access GRANTED by Server.");
    blinkLED(100, 2); // Success blink
    toggleLock(); // Toggle state
  } else {
    Serial.println("Access DENIED by Server.");
    // Error blink pattern?
    for(int i=0; i<5; i++) { blinkLED(50, 1); delay(50); }
  }

  rfid.PICC_HaltA();
  rfid.PCD_StopCrypto1();
}

bool validateCard(String id) {
  WiFiClient client;
  HTTPClient http;
  
  http.begin(client, serverRunUrl + "/check-card?nfcId=" + id);
  // http.addHeader("Content-Type", "application/json"); // Not needed for GET
  
  int httpCode = http.GET();
  
  bool success = false;
  if (httpCode > 0) {
    String payload = http.getString();
    Serial.println("Server Response: " + payload);
    if (payload == "OPEN") success = true;
  } else {
    Serial.printf("HTTP Failed: %s\n", http.errorToString(httpCode).c_str());
  }
  
  http.end();
  return success;
}

void pollServer() {
  WiFiClient client;
  HTTPClient http;
  
  // Start connection
  http.begin(client, serverRunUrl + "/poll"); // GET request
  int httpCode = http.GET();
  
  if (httpCode > 0) {
    String command = http.getString();
    // command is "OPEN", "CLOSE", or "NONE"
    
    if (command == "OPEN") {
      Serial.println(">>> Remote Command: OPEN (Unlock)");
      unlock(); 
    } else if (command == "CLOSE") {
      Serial.println(">>> Remote Command: CLOSE (Lock)");
      lock();
    }
  } 
  
  http.end();
}

void toggleLock() {
  if (lockOpen) {
    lock(); // If open, close it
  } else {
    unlock(); // If closed, open it
  }
}

void unlock() {
  if (lockOpen) return; // Already open
  digitalWrite(RELAY_PIN, LOW); // Relay ON (Unlock)
  lockOpen = true;
  Serial.println("Status: UNLOCKED");
}

void lock() {
  if (!lockOpen) return; // Already closed
  digitalWrite(RELAY_PIN, HIGH); // Relay OFF (Lock)
  lockOpen = false;
  Serial.println("Status: LOCKED");
}

void blinkLED(int duration, int times) {
  for (int i = 0; i < times; i++) {
    digitalWrite(LED_PIN, LOW);
    delay(duration);
    digitalWrite(LED_PIN, HIGH);
    if (i < times - 1) delay(duration);
  }
}
