class ProcessAiResponseJob < ApplicationJob
  queue_as :default

  def perform(message_id)
    VoiceAiService.call(message_id)
  end
end
