import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["startBtn", "stopBtn", "audioBlob"]

  connect() {
    console.log("connected")
    this.recorder = null
    this.chunks = []
  }

  async start() {
    const stream = await navigator.mediaDevices.getUserMedia({ audio: true })
    this.recorder = new MediaRecorder(stream)

    this.recorder.ondataavailable = (e) => this.chunks.push(e.data)
    
    this.recorder.onstop = () => {
      const blob = new Blob(this.chunks, { type: "audio/webm" })
      this.chunks = [] // Reset for next time
      
      // Create a file to send to Rails
      const file = new File([blob], "recording.webm", { type: "audio/webm" })
      const container = new DataTransfer()
      container.items.add(file)
      
      // Put the file into the hidden file field
      this.audioBlobTarget.files = container.files
      this.element.requestSubmit() // Auto-submit the form
    }

    this.recorder.start()
    this.toggleButtons(true)
  }

  stop() {
    this.recorder.stop()
    this.toggleButtons(false)
  }

  toggleButtons(isRecording) {
    this.startBtnTarget.classList.toggle("hidden", isRecording)
    this.stopBtnTarget.classList.toggle("hidden", !isRecording)
  }
}