require "./command"

module Tkx
  module Commands
    class Create < Command
      def initialize(repository : Tkx::TicketRepository, args : Array(String))
        super(repository, args)
        @opts = Ticket::Options.new
        @opts.assignee = Tkx::GitUser.name
      end

      @[Register(name: "create", usage: "create [title] [options]", summary: "Create ticket, prints ID", flags: :register_flags)]
      def run : Int32
        register_flags
        return 1 unless parser.parse!

        if (points = @opts.estimate) && !Ticket::ESTIMATES.includes?(points)
          return error("Error: invalid estimate '#{points}'. Must be one of: #{Ticket::ESTIMATES.join(" ")}")
        end

        if !@opts.parent.empty?
          @opts.parent = @repository.resolve_id(@opts.parent)
        end

        puts @repository.create(@opts).id
        0
      end

      def register_flags : Nil
        parser.flag("-d", "--description", desc: "Description text") { |v| @opts.description = v }
        parser.flag("--design", desc: "Design notes") { |v| @opts.design = v }
        parser.flag("--acceptance", desc: "Acceptance criteria") { |v| @opts.acceptance = v }
        parser.flag("-p", "--priority", desc: "Priority 0-4, 0=highest [default: 2]") { |v| @opts.priority = v }
        parser.flag("-t", "--type", desc: "Type (bug|feature|task|epic|chore) [default: task]") { |v| @opts.issue_type = v }
        parser.flag("-a", "--assignee", desc: "Assignee") { |v| @opts.assignee = v }
        parser.flag("-e", "--estimate", desc: "Story points (1|2|3|5|8|13)") { |v| @opts.estimate = v.to_i? || 0 }
        parser.flag("--external-ref", desc: "External reference (e.g., gh-123, JIRA-456)") { |v| @opts.external_ref = v }
        parser.flag("--parent", desc: "Parent ticket ID") { |v| @opts.parent = v }
        parser.flag("--tags", desc: "Comma-separated tags (e.g., --tags ui,backend,urgent)") { |v| @opts.tags = v }
        parser.positional { |v| @opts.title = v }
      end
    end
  end
end
