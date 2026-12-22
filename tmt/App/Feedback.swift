//
//  Feedback.swift
//  tmt
//
//  The optional sounds and vibration of a sheet. Off unless the study turns
//  them on, and saved with every session.
//

import AVFoundation
import TMTCore
import UIKit

@MainActor
final class Feedback {
    private let settings: TrailSessionRecord.Settings
    private var reachedPlayer: AVAudioPlayer?
    private var mistakePlayer: AVAudioPlayer?
    private let haptics = UINotificationFeedbackGenerator()

    init(settings: TrailSessionRecord.Settings) {
        self.settings = settings
        guard settings.soundOnReached || settings.soundOnMistake else { return }
        // Ambient: the sounds follow the device's silent switch and do not
        // stop other audio.
        try? AVAudioSession.sharedInstance().setCategory(.ambient)
        if settings.soundOnReached { reachedPlayer = Self.player("reached") }
        if settings.soundOnMistake { mistakePlayer = Self.player("mistake") }
    }

    private static func player(_ name: String) -> AVAudioPlayer? {
        guard let url = Bundle.main.url(forResource: name, withExtension: "wav") else { return nil }
        let player = try? AVAudioPlayer(contentsOf: url)
        player?.prepareToPlay()
        return player
    }

    func reached() {
        guard let reachedPlayer else { return }
        reachedPlayer.currentTime = 0
        reachedPlayer.play()
    }

    func mistake() {
        if let mistakePlayer {
            mistakePlayer.currentTime = 0
            mistakePlayer.play()
        }
        if settings.vibrationOnMistake {
            haptics.notificationOccurred(.error)
        }
    }
}
