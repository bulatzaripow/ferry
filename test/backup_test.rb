require_relative "test_helper"
require "logger"
require "stringio"
require "ferry/db"
require "ferry/store"
require "ferry/api_error"
require "ferry/backup"

class BackupTest < Minitest::Test
  class Telegram
    attr_reader :sent
    attr_accessor :error

    def initialize = @sent = []

    def send_document(chat_id:, io:, filename:)
      raise error if error

      @sent << { chat_id: chat_id, filename: filename, bytes: io.read }
    end
  end

  def setup
    @dir = Dir.mktmpdir
    @db = Ferry::DB.connect(File.join(@dir, "ferry.db"))
    @store = Ferry::Store.new(@db)
    @telegram = Telegram.new
    @log = StringIO.new
    @now = Time.utc(2026, 12, 8, 5)
  end

  def teardown
    @db.close
    FileUtils.remove_entry(@dir)
  end

  def test_sends_a_compressed_copy_of_the_database_to_the_owner
    archive("hello", @now.to_i)

    backup.check

    sent = @telegram.sent.fetch(0)
    assert_equal [42, "ferry-2026-12-08.db.gz"], sent.values_at(:chat_id, :filename)
    assert_equal ["hello"], messages_in(sent[:bytes])
  end

  def test_copy_has_no_expired_messages
    archive("expired", @now.to_i - Ferry::Store::MESSAGE_TTL - 1)

    backup.check

    assert_empty messages_in(@telegram.sent.fetch(0)[:bytes])
  end

  def test_sends_once_a_day_even_after_a_restart
    backup.check
    backup.check

    assert_equal 1, @telegram.sent.size

    @now += 24 * 3600
    backup.check

    assert_equal 2, @telegram.sent.size
  end

  def test_waits_for_the_configured_hour
    backup(hour: 6).check

    assert_empty @telegram.sent

    @now += 3600
    backup(hour: 6).check

    assert_equal 1, @telegram.sent.size
  end

  def test_nothing_is_sent_when_backups_are_switched_off
    @store.backups_enabled = false
    backup.check

    assert_empty @telegram.sent
  end

  def test_failed_send_is_logged_and_retried
    @telegram.error = Ferry::ApiError.new("sendDocument: bot can't initiate conversation", code: 403)
    backup.check

    assert_match "can't initiate conversation", @log.string

    @telegram.error = nil
    backup.check

    assert_equal 1, @telegram.sent.size
  end

  private

  # a new object every time, like after a restart
  def backup(hour: 0)
    Ferry::Backup.new(store: @store, telegram: @telegram, owner_id: 42, marker_path: File.join(@dir, "last_backup"),
                      hour: hour, logger: Logger.new(@log), clock: -> { @now })
  end

  def archive(text, now)
    @store.archive(source: "max", chat_id: -77, message_id: text, author: "Ivan", text: text, payload: {}, now: now)
  end

  def messages_in(gzipped)
    path = File.join(@dir, "restored.db")
    File.binwrite(path, Zlib.gunzip(gzipped))
    db = SQLite3::Database.new(path)
    db.execute("SELECT text FROM messages").flatten
  ensure
    db&.close
  end
end
