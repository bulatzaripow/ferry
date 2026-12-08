require_relative "test_helper"
require "logger"
require "ferry/db"
require "ferry/store"
require "ferry/menu"

class MenuTest < Minitest::Test
  OWNER = 42

  def setup
    @store = Ferry::Store.new(Ferry::DB.connect(":memory:"))
    @menu = Ferry::Menu.new(store: @store, owner_id: OWNER, logger: Logger.new(nil))
  end

  def test_start_shows_two_buttons
    answer = press("/start")

    assert_equal ["sendMessage", OWNER], answer.values_at(:method, :chat_id)
    assert_equal [%w[Start Configuration]], answer[:reply_markup][:keyboard]
    assert_equal answer, press("Start")
  end

  def test_configuration_offers_both_choices
    answer = press("Configuration")

    assert_equal "Daily backups: on", answer[:text]
    assert_equal [["Send backups", "Do not send backups"], ["Start"]], answer[:reply_markup][:keyboard]
  end

  def test_backups_can_be_switched_off_and_on
    assert_equal "Daily backups: off", press("Do not send backups")[:text]
    refute @store.backups_enabled?

    assert_equal "Daily backups: on", press("Send backups")[:text]
    assert @store.backups_enabled?
  end

  def test_only_the_owner_in_the_private_chat_is_answered
    assert_nil press("Do not send backups", from: 7, chat: 7)
    assert_nil press("Do not send backups", chat: -100)
    assert_nil press("hello")
    assert @store.backups_enabled?
  end

  private

  def press(text, from: OWNER, chat: OWNER)
    @menu.handle_telegram_update("message" => { "from" => { "id" => from }, "chat" => { "id" => chat }, "text" => text })
  end
end
