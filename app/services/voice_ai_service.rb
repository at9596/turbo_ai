require "gemini-ai"
require "google/cloud/text_to_speech"
require "google/cloud/speech"

class VoiceAiService
  def self.call(message_id)
    message = Message.find(message_id)
    chat = message.chat

    # 1. Speech-to-Text (Transcription)
    if message.audio_file.attached?
      stt_client = Google::Cloud::Speech.speech

      # Download binary data from Active Storage
      audio_content = message.audio_file.download

      stt_response = stt_client.recognize({
        recognizer: "projects/#{ENV['GCP_PROJECT_ID']}/locations/global/recognizers/_",
        content: audio_content,
        config: {
          auto_decoding_config: {},
          language_codes: [ "en-US" ],
          model: "long"
        }
      })

      transcription = stt_response.results.first&.alternatives&.first&.transcript

      # Update the message content so Gemini can read it
      message.update!(content: transcription) if transcription.present?
    end

    # 2. Gemini AI Processing
    prompt_text = message.content.presence || "Hello!"

    client = Gemini.new(
      credentials: {
        service: "generative-language-api",
        api_key: ENV["GOOGLE_GEMINI_API_KEY"],
        version: "v1beta"
      },
      options: {
        model: "gemini-2.5-flash"
      }
    )

    response = client.generate_content({
      contents: [ { role: "user", parts: [ { text: prompt_text } ] } ]
    })

    ai_text = response.dig("candidates", 0, "content", "parts", 0, "text")
    ai_message = chat.messages.create!(role: "assistant", content: ai_text)

    # 3. Text-to-Speech (Google TTS)
    tts_client = Google::Cloud::TextToSpeech.text_to_speech
    synthesis_input = { text: ai_text.truncate(1000) }
    voice = { language_code: "en-US", ssml_gender: :FEMALE }
    audio_config = { audio_encoding: :MP3 }

    tts_response = tts_client.synthesize_speech(
      input: synthesis_input,
      voice: voice,
      audio_config: audio_config
    )

    # 4. Save Audio file
    audio_filename = "message_#{ai_message.id}.mp3"
    audio_path = Rails.root.join("public", "audios", audio_filename)
    FileUtils.mkdir_p(File.dirname(audio_path))

    # Use binwrite to avoid any encoding/UTF-8 issues with binary data
    File.binwrite(audio_path, tts_response.audio_content)

    ai_message.update(audio_key: audio_filename)

    # 5. Broadcast via Turbo Streams
    ai_message.broadcast_append_to(
      chat,
      target: "messages_list",
      partial: "messages/message",
      locals: { message: ai_message }
    )
  end
end
