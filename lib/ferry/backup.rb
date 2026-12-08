require "logger"
require "tmpdir"
require "zlib"

module Ferry
  # Once a day sends a compressed copy of the database to the owner in a private chat with the bot.
  # The date of the last sent copy is kept in a file, so a restart does not send it twice.
  class Backup
    INTERVAL = 600 # how often to check whether today's copy is due; also the pause before a retry

    def initialize(store:, telegram:, owner_id:, marker_path:, hour:, logger: Logger.new($stdout),
                   interval: INTERVAL, clock: -> { Time.now })
      @store = store
      @telegram = telegram
      @owner_id = owner_id
      @marker_path = marker_path
      @hour = hour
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
      now = @clock.call.utc
      today = now.strftime("%Y-%m-%d")
      return if !@store.backups_enabled? || now.hour < @hour || last_sent == today

      send_copy(now, "ferry-#{today}.db.gz")
      File.write(@marker_path, today)
      @logger.info("backup: sent")
    rescue StandardError => e
      @logger.error("backup: #{e.class}: #{e.message}")
    end

    private

    def last_sent = (File.read(@marker_path).strip if File.exist?(@marker_path))

    def send_copy(now, filename)
      Dir.mktmpdir("ferry-backup") do |dir|
        copy = File.join(dir, "ferry.db")
        @store.snapshot(copy, now.to_i)

        archive = File.join(dir, filename)
        Zlib::GzipWriter.open(archive) { IO.copy_stream(copy, _1) }

        File.open(archive, "rb") { @telegram.send_document(chat_id: @owner_id, io: _1, filename: filename) }
      end
    end
  end
end
