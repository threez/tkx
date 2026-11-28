require "./command"

module Tkx
  module Commands
    class Phase < Command
      @force = false

      # Accepts both board labels (backlog, done) and stored statuses
      # (open, closed). NOTE: annotation args must be literals, so the
      # phase list below is written out by hand.
      @[Register(name: "phase", usage: "phase <id> <phase> [--force]", summary: "Move to a phase (backlog|ready|in_progress|review|done)", flags: :register_flags)]
      def run : Int32
        register_flags
        ids = [] of String
        parser.positional { |v| ids << v }
        return 1 unless parser.parse!
        return usage("phase <id> <phase> [--force]\nValid phases: #{labels.join(" ")}") if ids.size < 2

        status = to_status(ids[1])
        return 1 unless status

        ticket = @repository.find!(ids[0])
        if status == "ready" && ticket.estimate.nil? && !@force
          return error("Error: #{ticket.id} has no estimate. Run `#{Tkx.program_name} estimate #{ticket.id} <points>` first, or pass --force.")
        end

        ticket.status = status
        @repository.save(ticket)
        puts "Updated #{ticket.id} -> #{Ticket.phase_label(status)}"
        0
      end

      def register_flags : Nil
        parser.switch("--force", desc: "Allow moving to ready without an estimate") { @force = true }
      end

      private def labels : Array(String)
        Ticket::PHASES.map(&.last).to_a
      end

      private def to_status(raw : String) : String?
        normalized = Ticket.normalize_status(raw)
        return normalized if Ticket::STATUSES.includes?(normalized)

        error("Error: invalid phase '#{raw}'. Must be one of: #{labels.join(" ")}")
        nil
      end
    end
  end
end
