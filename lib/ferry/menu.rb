require "logger"

module Ferry
  # The buttons in the owner's private chat with the bot. They are plain keyboard buttons, so a press
  # arrives as an ordinary message, and the answer goes back in the webhook response.
  class Menu
    START = "Start".freeze
    CONFIGURATION = "Configuration".freeze
    SEND = "Send backups".freeze
    DO_NOT_SEND = "Do not send backups".freeze

    MAIN_KEYBOARD = [[START, CONFIGURATION]].freeze
    CONFIGURATION_KEYBOARD = [[SEND, DO_NOT_SEND], [START]].freeze

    def initialize(store:, owner_id:, logger: Logger.new($stdout))
      @store = store
      @owner_id = owner_id
      @logger = logger
    end

    # Returns the answer as a Bot API call, or nil when the update is not for the menu
    def handle_telegram_update(update)
      message = update["message"]
      return unless message && message.dig("from", "id") == @owner_id && message.dig("chat", "id") == @owner_id

      case message["text"]
      when START, "/start"
        answer("I will send you the database backups here.\n#{status}", MAIN_KEYBOARD)
      when CONFIGURATION
        answer(status, CONFIGURATION_KEYBOARD)
      when SEND        then switch(true)
      when DO_NOT_SEND then switch(false)
      end
    end

    private

    def switch(enabled)
      @store.backups_enabled = enabled
      @logger.info("menu: backups #{enabled ? "on" : "off"}")
      answer(status, MAIN_KEYBOARD)
    end

    def status = "Daily backups: #{@store.backups_enabled? ? "on" : "off"}"

    def answer(text, keyboard)
      { method: "sendMessage", chat_id: @owner_id, text: text,
        reply_markup: { keyboard: keyboard, resize_keyboard: true, is_persistent: true } }
    end
  end
end
