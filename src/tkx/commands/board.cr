require "./command"
require "../board"

module Tkx
  module Commands
    class BoardCommand < Command
      @width : Int32? = nil

      @[Register(name: "board", usage: "board [--width N]", summary: "Show the kanban board (phases as columns)", flags: :register_flags)]
      def run : Int32
        register_flags
        return 1 unless parser.parse!

        puts Board.new(@repository.all).render(@width || terminal_width)
        0
      end

      def register_flags : Nil
        parser.flag("-w", "--width", desc: "Output width in columns [default: $COLUMNS or 120]") { |v| @width = v.to_i? }
      end

      private def terminal_width : Int32
        ENV["COLUMNS"]?.try(&.to_i?) || 120
      end
    end
  end
end
