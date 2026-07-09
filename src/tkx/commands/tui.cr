require "tui"
require "../tui/app"
require "./command"

module Tkx
  module Commands
    class Tui < Command
      @[Register(name: "tui", usage: "tui", summary: "Interactive terminal UI for browsing, filtering, and editing tickets")]
      def run : Int32
        Tkx::Tui::App.new(@repository).run
        0
      end
    end
  end
end
