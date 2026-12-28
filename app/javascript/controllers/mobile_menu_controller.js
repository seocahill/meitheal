import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["menu", "button", "openIcon", "closeIcon"]

  toggle() {
    this.menuTarget.classList.toggle("hidden")
    this.updateButton()

    if (this.hasOpenIconTarget && this.hasCloseIconTarget) {
      this.openIconTarget.classList.toggle("hidden")
      this.closeIconTarget.classList.toggle("hidden")
    }
  }

  close() {
    // Closing hides whatever had focus inside the menu, so hand focus back to the button.
    if (this.hasButtonTarget && this.menuTarget.contains(document.activeElement)) this.buttonTarget.focus()

    this.menuTarget.classList.add("hidden")
    this.updateButton()

    if (this.hasOpenIconTarget && this.hasCloseIconTarget) {
      this.openIconTarget.classList.remove("hidden")
      this.closeIconTarget.classList.add("hidden")
    }
  }

  // Focus must not move to controls hidden behind the open menu.
  closeOnFocusOutside({ target }) {
    if (target instanceof Node && !this.element.contains(target)) this.close()
  }

  // Tells screen readers whether the menu is open.
  updateButton() {
    if (this.hasButtonTarget) {
      this.buttonTarget.setAttribute("aria-expanded", !this.menuTarget.classList.contains("hidden"))
    }
  }
}
