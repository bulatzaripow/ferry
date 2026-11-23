require "logger"

module Ferry
  # Webhooks can disappear without a trace (another process on the same token, Max dropping the
  # subscription after an outage). Every few minutes this checks both and registers them again.
  # Telegram's backlog is kept: a gap of a few minutes is worth forwarding.
  class Watchdog
    INTERVAL = 300

    def initialize(telegram:, max:, config:, logger: Logger.new($stdout), interval: INTERVAL, clock: -> { Time.now.to_i })
      @telegram = telegram
      @max = max
      @config = config
      @logger = logger
      @interval = interval
      @clock = clock
    end

    def start
      @thread = Thread.new do
        loop do
          check
          sleep @interval
        end
      end
    end

    def stop = @thread&.kill

    def check
      guard("telegram") { check_telegram }
      guard("max") { check_max }
    end

    private

    def check_telegram
      url = "#{@config.public_url}/telegram"
      info = @telegram.webhook_info

      if info["url"] != url
        @logger.warn("watchdog: telegram webhook is #{info["url"].to_s.empty? ? "missing" : "#{info["url"]}"}, setting #{url}")
        @telegram.set_webhook(url: url, secret: @config.tg_webhook_secret, drop_pending: false)
      elsif info["last_error_message"] && info["last_error_date"].to_i > @clock.call - 2 * @interval
        @logger.warn("watchdog: telegram can't deliver updates: #{info["last_error_message"]}")
      end
    end

    def check_max
      url = "#{@config.public_url}/max"
      return if @max.subscriptions.any? { _1["url"] == url }

      @logger.warn("watchdog: max subscription is missing, subscribing #{url}")
      @max.subscribe(url: url, secret: @config.max_webhook_secret)
    end

    def guard(name)
      yield
    rescue StandardError => e
      @logger.error("watchdog: #{name}: #{e.class}: #{e.message}")
    end
  end
end
