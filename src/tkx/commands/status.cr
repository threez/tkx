require "./command"

module Tkx
  module Commands
    class Status < Command
      VALID_STATUSES = {"open", "in_progress", "closed"}

      @[Register(usage: "start <id>", summary: "Set status to in_progress")]
      def start : Int32
        transition("start", "in_progress")
      end

      @[Register(usage: "close <id>", summary: "Set status to closed")]
      def close : Int32
        transition("close", "closed")
      end

      @[Register(usage: "reopen <id>", summary: "Set status to open")]
      def reopen : Int32
        transition("reopen", "open")
      end

      # NOTE: annotation args must be compile-time literals, so this
      # summary can't interpolate VALID_STATUSES -- keep it in sync by
      # hand if that set ever changes.
      @[Register(name: "status", usage: "status <id> <status>", summary: "Update status (open|in_progress|closed)")]
      def run : Int32
        return usage("status <id> <status>\nValid statuses: #{VALID_STATUSES.join(" ")}") if @args.size < 2

        status = @args[1]
        return 1 unless validate_one_of(status, VALID_STATUSES, "status")

        perform(@args[0], status)
      end

      private def transition(cmd : String, status : String) : Int32
        return usage("#{cmd} <id>") if @args.empty?

        perform(@args[0], status)
      end

      private def perform(id_arg : String, status : String) : Int32
        ticket = @repository.find!(id_arg)
        ticket.status = status
        @repository.save(ticket)
        puts "Updated #{ticket.id} -> #{status}"
        0
      end
    end
  end
end
