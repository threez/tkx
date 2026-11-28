require "tui"
require "../tui/app"
require "./command"

module Tkx
  module Commands
    class Tui < Command
      @refresh : Float64? = Tkx::Tui::App::DEFAULT_REFRESH.total_seconds

      @[Register(name: "tui", usage: "tui [--refresh SECONDS]", summary: "Interactive terminal UI for browsing, filtering, and editing tickets", flags: :register_flags)]
      def run : Int32
        register_flags
        return 1 unless parser.parse!

        seconds = @refresh
        return error("Error: --refresh needs a number of seconds (0 turns automatic refresh off)") if seconds.nil? || seconds < 0

        Tkx::Tui::App.new(@repository, seconds.seconds).run
        0
      end

      def register_flags : Nil
        parser.flag("-r", "--refresh", desc: "Reload when tickets change on disk, every SECONDS [default: 2, 0 = off]") { |v| @refresh = v.to_f? }
      end
    end
  end
end
