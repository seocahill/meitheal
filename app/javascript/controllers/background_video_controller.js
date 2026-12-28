import { Controller } from "@hotwired/stimulus"

// Lets visitors pause and restart a decorative background video. The button
// starts hidden and stays so for visitors who asked for reduced motion,
// because the video is never loaded for them.
export default class extends Controller {
  static targets = ["video", "button"]
  static values = { pauseLabel: String, playLabel: String }

  connect() {
    if (window.matchMedia("(prefers-reduced-motion: reduce)").matches) return

    this.buttonTarget.hidden = false
    this.updateButton()
  }

  toggle() {
    if (this.videoTarget.paused) {
      // Browsers can refuse to play, for example in low power mode.
      this.videoTarget.play().catch(() => this.updateButton())
    } else {
      this.videoTarget.pause()
    }
  }

  updateButton() {
    this.buttonTarget.textContent = this.videoTarget.paused ? this.playLabelValue : this.pauseLabelValue
  }
}
