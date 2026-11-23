require_relative "test_helper"
require "logger"
require "stringio"
require "ferry/config"
require "ferry/watchdog"

class WatchdogTest < Minitest::Test
  Config = Struct.new(:public_url, :tg_webhook_secret, :max_webhook_secret)

  class Telegram
    attr_reader :set
    attr_accessor :info, :error

    def initialize(info) = @info = info

    def webhook_info = @error ? raise(@error) : @info

    def set_webhook(**args) = (@set ||= []) << args
  end

  class Max
    attr_reader :subscribed

    def initialize(subscriptions) = @subscriptions = subscriptions

    def subscriptions = @subscriptions

    def subscribe(**args) = (@subscribed ||= []) << args
  end

  def setup
    @log = StringIO.new
  end

  def test_healthy_webhooks_are_left_alone
    telegram = Telegram.new("url" => "https://f.example/telegram")
    max = Max.new([{ "url" => "https://f.example/max" }])

    watchdog(telegram, max).check

    assert_nil telegram.set
    assert_nil max.subscribed
    assert_empty @log.string
  end

  def test_missing_telegram_webhook_is_set_again_without_dropping_updates
    telegram = Telegram.new("url" => "")

    watchdog(telegram, healthy_max).check

    assert_equal [{ url: "https://f.example/telegram", secret: "tg-secret", drop_pending: false }], telegram.set
    assert_match(/telegram webhook is missing/, @log.string)
  end

  def test_foreign_telegram_webhook_is_replaced
    telegram = Telegram.new("url" => "https://other.example/hook")

    watchdog(telegram, healthy_max).check

    assert_equal 1, telegram.set.size
    assert_match(%r{other.example/hook}, @log.string)
  end

  def test_missing_max_subscription_is_made_again
    max = Max.new([{ "url" => "https://other.example/max" }])

    watchdog(healthy_telegram, max).check

    assert_equal [{ url: "https://f.example/max", secret: "max-secret" }], max.subscribed
  end

  def test_recent_telegram_delivery_error_is_logged
    telegram = Telegram.new("url" => "https://f.example/telegram",
                            "last_error_message" => "Wrong response: 401", "last_error_date" => 990)

    watchdog(telegram, healthy_max).check

    assert_nil telegram.set
    assert_match(/can't deliver updates: Wrong response: 401/, @log.string)
  end

  def test_old_telegram_delivery_error_is_ignored
    telegram = Telegram.new("url" => "https://f.example/telegram",
                            "last_error_message" => "old", "last_error_date" => 1)

    watchdog(telegram, healthy_max).check

    assert_empty @log.string
  end

  def test_failure_of_one_check_does_not_stop_the_other
    telegram = healthy_telegram
    telegram.error = RuntimeError.new("boom")
    max = Max.new([])

    watchdog(telegram, max).check

    assert_match(/watchdog: telegram: RuntimeError: boom/, @log.string)
    assert_equal 1, max.subscribed.size
  end

  private

  def healthy_telegram = Telegram.new("url" => "https://f.example/telegram")

  def healthy_max = Max.new([{ "url" => "https://f.example/max" }])

  def watchdog(telegram, max)
    Ferry::Watchdog.new(telegram: telegram, max: max, config: Config.new("https://f.example", "tg-secret", "max-secret"),
                        logger: Logger.new(@log), interval: 300, clock: -> { 1000 })
  end
end
