require "./command"
require "../board"

module Tkx
  module Commands
    class Rank < Command
      # Orders a ticket within its current phase. Positions are 1-based.
      @[Register(name: "rank", usage: "rank <id> <top|up|down|bottom|position>", summary: "Reorder a ticket within its phase")]
      def run : Int32
        return usage("rank <id> <top|up|down|bottom|position>") if @args.size < 2

        ticket = @repository.find!(@args[0])
        result = Board.reorder(@repository, ticket, @args[1])
        return error("Error: invalid position '#{@args[1]}'. Use #{Board::REORDER_MOVES.join("|")} or a position number") unless result

        position, size = result
        puts "Ranked #{ticket.id} at position #{position} of #{size}"
        0
      end
    end
  end
end
