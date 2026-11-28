require "./command"

module Tkx
  module Commands
    class Estimate < Command
      # NOTE: annotation args must be literals -- keep the allowed values in
      # this usage line in sync with Ticket::ESTIMATES by hand.
      @[Register(name: "estimate", usage: "estimate <id> <points|none>", summary: "Set story points (1|2|3|5|8|13)")]
      def run : Int32
        return usage("estimate <id> <points|none>\nValid points: #{Ticket::ESTIMATES.join(" ")}") if @args.size < 2

        points = parse_points(@args[1])
        return 1 if points == :invalid

        ticket = @repository.find!(@args[0])
        ticket.estimate = points.as(Int32?)
        @repository.save(ticket)
        puts "Updated #{ticket.id} estimate -> #{points || "none"}"
        0
      end

      private def parse_points(raw : String) : Int32? | Symbol
        return if raw == "none"

        value = raw.to_i?
        unless value && Ticket::ESTIMATES.includes?(value)
          error("Error: invalid estimate '#{raw}'. Must be one of: #{Ticket::ESTIMATES.join(" ")} (or none)")
          return :invalid
        end
        value
      end
    end
  end
end
