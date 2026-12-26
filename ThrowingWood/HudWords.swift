import KubbPitch
import KubbRenderer
import UIKit

/// The engine's prompts are the crank's; on the linear meter they read as its own motion.
func linearWords(_ prompt: String?) -> String? {
  switch prompt {
  case "WIND BACK": gameText("DRAW BACK")
  case "FLICK!": gameText("FLING!")
  case "CRANK DOWN": gameText("BACK TO MIDDLE")
  default: prompt.map(ScreenWords.shared.label)
  }
}

/// The engine's idle prompt as the timed throw reads it (the web trial's timedDial): its
/// WIND BACK is the clock's, so the meter says PULL, LET GO, TAP; the rest as each meter
/// words them.
func timedWords(_ prompt: String?, linear: Bool) -> String? {
  if prompt == "WIND BACK" { return TimedThrow.idlePrompt }
  return linear ? linearWords(prompt) : prompt.map(ScreenWords.shared.label)
}
