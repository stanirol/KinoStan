import Foundation
import AVFoundation
import AudioToolbox
enum Alertes{static func preparer(){try? AVAudioSession.sharedInstance().setCategory(.playback,mode:.default,options:[.mixWithOthers]);try? AVAudioSession.sharedInstance().setActive(true)};static func signaler(){AudioServicesPlaySystemSound(1057);AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)}}
