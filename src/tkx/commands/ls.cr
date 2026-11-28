require "./command"

module Tkx
  module Commands
    class Ls < Command
      def initialize(repository : Tkx::TicketRepository, args : Array(String))
        super(repository, args)
        @status_filter = ""
        @assignee_filter = ""
        @tag_filter = ""
      end

      @[Register(name: "ls", usage: "ls [options]", summary: "List tickets with optional filters", flags: :register_flags)]
      @[Register(name: "list", usage: "list [options]", summary: "List tickets with optional filters (alias for ls)", flags: :register_flags)]
      def run : Int32
        register_flags
        return 1 unless parser.parse!

        @repository.all.each do |ticket|
          next if ticket.id.empty?
          next if !@status_filter.empty? && ticket.status != @status_filter
          next if !@assignee_filter.empty? && ticket.assignee != @assignee_filter
          next if !@tag_filter.empty? && !ticket.has_tag?(@tag_filter)

          suffix = ticket.deps.empty? ? "" : " <- #{Format.new(ticket.deps).bracket_list}"
          puts "%-8s [%s] - %s%s" % [ticket.id, ticket.status, ticket.title, suffix]
        end
        0
      end

      def register_flags : Nil
        parser.flag("--status", desc: "Filter by status (open|ready|in_progress|review|closed)") { |v| @status_filter = v }
        parser.flag("-a", "--assignee", desc: "Filter by assignee") { |v| @assignee_filter = v }
        parser.flag("-T", "--tag", desc: "Filter by tag") { |v| @tag_filter = v }
      end
    end
  end
end
