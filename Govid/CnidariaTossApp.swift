//
//  CnidariaTossApp.swift
//  Govid
//
//  Created by jorge ivan ramirez-franco on 9/23/25.
//


//
//  CnidariaToss.swift
//  v0.9 – Dynamic catch/crash classifier (impact duration + height-scaled peak)
//

import SwiftUI
import CoreMotion

@main
struct CnidariaTossApp: App {
    var body: some Scene {
        WindowGroup {
            SplashView()   // show splash first
        }
    }
}


@MainActor
final class TossEngine: ObservableObject {
    enum State: String { case disarmed = "Disarmed", armed = "Armed", inFlight = "In Flight", caught = "Caught", crashed = "Crashed", rejected = "Rejected" }

    // UI
    @Published var state: State = .disarmed
    @Published var info: String = ""
    @Published var samples: Int = 0

    // Debug HUD
    @Published var dbg_up: Double = 0      // upward accel (g)
    @Published var dbg_absA: Double = 0    // |a| including gravity (g)
    @Published var dbg_w: Double = 0       // rad/s (sum abs)
    @Published var dbg_peakG: Double = 0
    @Published var dbg_imp: Double = 0
    @Published var dbg_flightMs: Double = 0
    @Published var dbg_contactMs: Double = 0

    // Metrics
    @Published var height: Double = 0
    @Published var spinRevs: Double = 0
    @Published var drift: Double = 0
    @Published var catchQuality: Double = 0
    @Published var score: Double = 0

    private let mm = CMMotionManager()
    private let queue = OperationQueue()

    // smoothing
    private var emaUp: Double = 0
    private var emaAbsA: Double = 0
    private var emaW: Double = 0
    private let alpha = 0.25

    // timing
    private var lastTS: TimeInterval?
    private var tossStart: TimeInterval?
    private var contactStart: TimeInterval?
    private var contactEnd: TimeInterval?

    // accumulators
    private var spinIntegral: Double = 0
    private var impulse: Double = 0
    private var peakG: Double = 0

    // arming
    private var ignoreUntil: TimeInterval?
    private var launchCandidate: TimeInterval?

    // tunables
    private let settleMs: Double = 250
    // launch
    private let pushG: Double = 0.35
    private let pushConfirmMs: Double = 60
    private let freefallG: Double = 0.25
    private let freefallConfirmMs: Double = 70
    private let maxLaunchW: Double = 9.0
    private let minFlightMs: Double = 160

    // calm window after contact
    private let calmLow: Double = 0.50
    private let calmHigh: Double = 2.70
    private let calmW: Double = 3.6
    private let calmHoldMs: Double = 110

    // impact duration heuristics (hand vs floor)
    private let minHandContactMs: Double = 55    // hand squeeze usually >= 60ms
    private let maxFloorContactMs: Double = 25   // floor spikes are very brief

    // dynamic peak acceptance: base + k * sqrt(heightMeters)
    private let acceptPeakBaseG: Double = 8.8
    private let acceptPeakK: Double = 1.05

    // hard crash if absurdly high peak
    private let hardCrashG: Double = 16.0

    // state flags
    private var motionOn = false

    func arm() {
        resetRound()
        state = .armed
        info = "Armed — give it a clean upward pop"
        ignoreUntil = CACurrentMediaTime() + settleMs/1000.0

        guard mm.isDeviceMotionAvailable else { info = "DeviceMotion unavailable"; return }
        mm.deviceMotionUpdateInterval = 1.0/200.0
        queue.qualityOfService = .userInteractive
        mm.startDeviceMotionUpdates(using: .xArbitraryZVertical, to: queue) { [weak self] dm, _ in
            self?.onMotion(dm)
        }
        motionOn = true
    }

    func disarm() {
        if motionOn { mm.stopDeviceMotionUpdates(); motionOn = false }
        if state == .inFlight { state = .rejected }
        info = "Disarmed"
        state = .disarmed
    }

    private nonisolated func onMotion(_ dm: CMDeviceMotion?) {
        guard let dm else { return }
        let ts = dm.timestamp

        let ua = dm.userAcceleration
        let g = dm.gravity
        let w = dm.rotationRate

        // project user-accel along -gravity to get "upward"
        let gmag = max(0.001, sqrt(g.x*g.x + g.y*g.y + g.z*g.z))
        let up = -((ua.x*g.x + ua.y*g.y + ua.z*g.z) / gmag)
        let absA = sqrt(pow(ua.x+g.x,2) + pow(ua.y+g.y,2) + pow(ua.z+g.z,2))
        let wMag = abs(w.x) + abs(w.y) + abs(w.z)

        Task { @MainActor [weak self] in
            guard let self else { return }
            let prev = self.lastTS
            self.lastTS = ts
            let dt = prev != nil ? max(0, ts - prev!) : 1.0/200.0
            if dt <= 0 { return }

            self.samples += 1

            // EMA
            self.emaUp  += self.alpha * (up   - self.emaUp)
            self.emaAbsA += self.alpha * (absA - self.emaAbsA)
            self.emaW   += self.alpha * (wMag - self.emaW)

            self.dbg_up = self.emaUp
            self.dbg_absA = self.emaAbsA
            self.dbg_w = self.emaW

            // arming settle
            if let t = self.ignoreUntil, CACurrentMediaTime() < t {
                self.launchCandidate = nil
                return
            }

            // ---- Launch ----
            if self.state == .armed {
                if self.emaW > self.maxLaunchW {
                    self.launchCandidate = nil
                    self.info = "Hold steady…"
                } else if self.emaUp >= self.pushG {
                    if self.launchCandidate == nil { self.launchCandidate = ts }
                    let ms = (ts - (self.launchCandidate ?? ts))*1000.0
                    self.info = String(format: "Primed… %.0fms", max(0, self.pushConfirmMs - ms))
                    if ms >= self.pushConfirmMs { self.startFlight(at: self.launchCandidate!) }
                } else if self.emaAbsA < self.freefallG {
                    if self.launchCandidate == nil { self.launchCandidate = ts }
                    let ms = (ts - (self.launchCandidate ?? ts))*1000.0
                    self.info = String(format: "Primed(ff)… %.0fms", max(0, self.freefallConfirmMs - ms))
                    if ms >= self.freefallConfirmMs { self.startFlight(at: self.launchCandidate!) }
                } else {
                    if let cand = self.launchCandidate, (ts - cand)*1000.0 > 300 { self.launchCandidate = nil }
                }
                return
            }

            guard self.state == .inFlight else { return }

            // integrate spin and impulse
            self.spinIntegral += self.emaW * dt
            let over1g = max(0.0, self.emaAbsA - 1.0)
            self.impulse += over1g * dt

            // contact detection
            let entering = (self.contactStart == nil) && (self.emaAbsA > 1.08)
            let inContact = self.contactStart != nil
            let leaving = inContact && (self.emaAbsA <= 1.05)

            if entering {
                self.contactStart = ts
                self.contactEnd = nil
                self.peakG = self.emaAbsA
            }
            if inContact {
                self.peakG = max(self.peakG, self.emaAbsA)
            }
            if leaving {
                self.contactEnd = ts
            }

            self.dbg_peakG = self.peakG
            self.dbg_imp = self.impulse

            // live flight ms
            if let t0 = self.tossStart {
                self.dbg_flightMs = (ts - t0) * 1000.0
            }

            // classify when post-contact calm or hard crash
            if self.peakG >= self.hardCrashG {
                self.finishCrash(time: ts)
                return
            }

            // Require calm window after contact
            if let tEnd = self.contactEnd {
                let calmAccel = (self.emaAbsA > self.calmLow && self.emaAbsA < self.calmHigh)
                let calmRot = self.emaW < self.calmW
                if calmAccel && calmRot {
                    let calmMs = (ts - tEnd)*1000.0
                    if calmMs >= self.calmHoldMs {
                        // compute contact duration
                        let contactMs = ((tEnd - (self.contactStart ?? tEnd)) * 1000.0)
                        self.dbg_contactMs = contactMs
                        self.decideCatchOrCrash(finalTS: ts, contactMs: contactMs)
                        return
                    }
                }
            }
        }
    }

    private func startFlight(at t: TimeInterval) {
        state = .inFlight
        info = "In Flight"
        tossStart = t
        spinIntegral = 0
        impulse = 0
        peakG = 0
        contactStart = nil
        contactEnd = nil
    }

    private func decideCatchOrCrash(finalTS ts: TimeInterval, contactMs: Double) {
        // compute height via time-of-flight; cap only for sanity
        let t = max(0.0, ts - (tossStart ?? ts))
        let h = 0.5 * 9.80665 * pow(t/2, 2)
        let heightMeters = min(h, 20.0)
        height = heightMeters
        spinRevs = spinIntegral / (2 * .pi)

        // dynamic peak acceptance grows with height
        let acceptPeak = acceptPeakBaseG + acceptPeakK * sqrt(max(0.0, heightMeters))
        // second signal: impact duration (hand longer, floor shorter)
        let looksLikeHand = contactMs >= minHandContactMs
        let looksLikeFloor = contactMs <= maxFloorContactMs

        // combine rules
        var caught = false
        if peakG <= acceptPeak && looksLikeHand {
            caught = true
        } else if peakG <= (acceptPeak - 0.8) && !looksLikeFloor {
            // slightly conservative but still allow if not a sharp spike
            caught = true
        }

        if caught {
            // drift proxy
            drift = max(0, min(3.0, impulse * 0.35))
            // catch quality: lower peak + longer cushion => better
            let cush = min(1.0, max(0.0, (contactMs - 40.0)/140.0)) // 0..1
            let peakScore = max(0.0, (acceptPeak - peakG) / max(acceptPeak, 0.01))
            catchQuality = (0.6*peakScore + 0.4*cush) * 10.0
            score = max(0.0, 30*height + 12*spinRevs + 8*(catchQuality/10.0) - 6*drift)
            state = .caught
            info = String(format: "Caught • peak %.1fg, contact %.0fms", peakG, contactMs)
            disarm()
        } else {
            finishCrash(time: ts)
        }
    }

    private func finishCrash(time ts: TimeInterval) {
        let t = max(0.0, ts - (tossStart ?? ts))
        height = 0.5 * 9.80665 * pow(t/2, 2)
        spinRevs = spinIntegral / (2 * .pi)
        drift = max(0, min(3.0, impulse * 0.5))
        catchQuality = 0
        score = 0
        state = .crashed
        info = String(format: "Crashed • peak %.1fg, contact %.0fms", peakG, dbg_contactMs)
        disarm()
    }

    private func resetRound() {
        samples = 0
        emaUp = 0; emaAbsA = 0; emaW = 0
        lastTS = nil; tossStart = nil
        contactStart = nil; contactEnd = nil
        spinIntegral = 0; impulse = 0; peakG = 0
        height = 0; spinRevs = 0; drift = 0; catchQuality = 0; score = 0
        dbg_peakG = 0; dbg_imp = 0; dbg_up = 0; dbg_absA = 0; dbg_w = 0; dbg_flightMs = 0; dbg_contactMs = 0
    }
}

// MARK: - UI
import SwiftUI

struct MainView: View {
    @StateObject private var engine = TossEngine()

    var body: some View {
        ZStack {
            // 🌌 Futuristic gradient background
            LinearGradient(
                colors: [
                    Color(red: 0.02, green: 0.02, blue: 0.08),   // deep space
                    Color(red: 0.04, green: 0.25, blue: 0.40)   // teal glow
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            VStack(spacing: 20) {
                // 🔥 Game title
                Text("Cnidaria Toss")
                    .font(.system(size: 32, weight: .bold, design: .rounded))
                    .foregroundColor(.cyan)
                    .shadow(color: .cyan.opacity(0.8), radius: 12, x: 0, y: 0)

                // 🟢 State display
                Text(engine.state.rawValue)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(
                        engine.state == .crashed || engine.state == .rejected
                        ? .red
                        : (engine.state == .caught ? .green : .white.opacity(0.8))
                    )
                    .shadow(color: .black, radius: 4, x: 0, y: 2)

                // 🧪 Debug HUD
                VStack(spacing: 6) {
                    Text("Samples: \(engine.samples)")
                        .font(.footnote).foregroundColor(.white.opacity(0.7))
                    
                    HStack(spacing: 12) {
                        Text(String(format: "↑Accel: %.2f g", engine.dbg_up))
                        Text(String(format: "|a|: %.2f g", engine.dbg_absA))
                        Text(String(format: "ω: %.1f rad/s", engine.dbg_w))
                    }.font(.caption2).foregroundStyle(.white.opacity(0.7))
                    
                    HStack(spacing: 12) {
                        Text(String(format: "peak: %.1f g", engine.dbg_peakG))
                        Text(String(format: "imp: %.2f", engine.dbg_imp))
                        Text(String(format: "flight: %.0f ms", engine.dbg_flightMs))
                        Text(String(format: "contact: %.0f ms", engine.dbg_contactMs))
                    }.font(.caption2).foregroundStyle(.white.opacity(0.7))
                }
                .padding()
                .background(.ultraThinMaterial)
                .clipShape(RoundedRectangle(cornerRadius: 12))

                // 🎛 Controls
                HStack(spacing: 16) {
                    Button("Arm Toss") { engine.arm() }
                        .buttonStyle(NeonButtonStyle(color: .green))
                        .disabled(engine.state == .inFlight || engine.state == .armed)
                    
                    Button("Disarm") { engine.disarm() }
                        .buttonStyle(NeonButtonStyle(color: .red))
                        .disabled(engine.state == .disarmed)
                }

                // 📊 Metrics panel
                VStack(alignment: .leading, spacing: 8) {
                    Text(String(format: "Height: %.2f m", engine.height))
                    Text(String(format: "Spin: %.2f revs", engine.spinRevs))
                    Text(String(format: "Drift: %.2f", engine.drift))
                    Text(String(format: "Catch Quality: %.1f / 10", engine.catchQuality))
                    Divider()
                    Text(String(format: "Score: %.2f", engine.score))
                        .font(.title.bold())
                        .foregroundColor(.cyan)
                        .shadow(color: .cyan, radius: 12, x: 0, y: 0)
                }
                .padding()
                .background(.ultraThinMaterial)
                .clipShape(RoundedRectangle(cornerRadius: 16))

                Spacer()
                
                Text(engine.info)
                    .font(.footnote)
                    .foregroundColor(.white.opacity(0.8))
            }
            .padding()
        }
    }
}

// MARK: - Neon Button Style
struct NeonButtonStyle: ButtonStyle {
    var color: Color
    
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline.bold())
            .padding(.horizontal, 24)
            .padding(.vertical, 10)
            .background(color.opacity(configuration.isPressed ? 0.5 : 0.8))
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .shadow(color: color, radius: 10, x: 0, y: 0)
            .foregroundColor(.white)
    }
}
