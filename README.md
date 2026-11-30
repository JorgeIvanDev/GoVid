# GoVid
# Govid 🎮
Powered by **Cnidaria**

> **PLAY ONLINE. MEET OFFLINE.** All work here follows the founder's [constitution](docs/CNIDARIA-CONSTITUTION.md). See [`AGENTS.md`](AGENTS.md) for how it applies to this app.

Govid is a SwiftUI prototype game where you toss your iPhone (safely!) and the app uses Core Motion to classify the toss as **Caught** or **Crashed**.  
It tracks height, spin, drift, and catch quality to generate a score.

---

## ✨ Features
- 🎲 Motion-based toss detection using Core Motion  
- 📈 Real-time feedback on height, spin, drift, and quality  
- 🎨 Animated splash screen with the Cnidaria logo  
- 🛠 Modular SwiftUI structure (`SplashView`, `LogoFlipKit`, `MainView`)  

---

## 📸 Screenshots
*(Add screenshots here once you run it on your iPhone)*

---

## 🚀 Getting Started

### Requirements
- Xcode 16+
- iOS 17+ device (motion required — simulator won’t detect tosses)
- Apple Developer account (for signing and testing on device)

### Installation
Clone this repo:
```bash
git clone https://github.com/JorgeIvanDev/Govid.git
cd Govid
