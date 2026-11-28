require "../git_user"
require "./command"

module Tkx
  module Commands
    class Listing < Command
      def initialize(repository : Tkx::TicketRepository, args : Array(String))
        super(repository, args)
        @assignee_filter = ""
        @tag_filter = ""
        @limit = 20
        @status_filter = nil.as(Set(String)?)
      end

      @[Register(usage: "open", summary: "List all open tickets")]
      def open : Int32
        list_by_status(Set{"open"})
      end

      # "Active" mirrors the TUI's default table filter (see
      # TicketTableSource::STATUS_FILTERS) -- every phase except done.
      @[Register(usage: "active", summary: "List all tickets that are not done (backlog, ready, in_progress, review)")]
      def active : Int32
        list_by_status(Set{"open", "ready", "in_progress", "review"})
      end

      # Every ticket assigned to the current git user (see Tkx::GitUser),
      # across all statuses by default -- --active/--open/--in_progress
      # narrow that down the same way TicketTableSource's status filter
      # does, without needing a --closed of their own (use `closed -a` for
      # that).
      @[Register(usage: "mine [--active|--open|--in_progress]", summary: "List tickets assigned to you (git user.name)", flags: :register_mine_flags)]
      def mine : Int32
        me = Tkx::GitUser.name
        return error("Error: no git user.name configured") if me.empty?

        register_mine_flags
        return 1 unless parser.parse!

        rows = @repository.all.select do |ticket|
          ticket.assignee == me && (@status_filter.try(&.includes?(ticket.status)) != false)
        end
        print_rows(rows)
        0
      end

      def register_mine_flags : Nil
        parser.switch("--active", desc: "Only tickets that are not done") { @status_filter = Set{"open", "ready", "in_progress", "review"} }
        parser.switch("--open", desc: "Only open") { @status_filter = Set{"open"} }
        parser.switch("--in_progress", desc: "Only in_progress") { @status_filter = Set{"in_progress"} }
      end

      @[Register(usage: "ready [options]", summary: "List unfinished tickets whose deps are resolved (unblocked; not the 'ready' phase)", flags: :register_assignee_tag_flags)]
      def ready : Int32
        register_assignee_tag_flags
        return 1 unless parser.parse!

        rows = @repository.ready.select do |ticket|
          (@assignee_filter.empty? || ticket.assignee == @assignee_filter) &&
            (@tag_filter.empty? || ticket.has_tag?(@tag_filter))
        end
        print_rows(rows)
        0
      end

      @[Register(usage: "blocked [options]", summary: "List unfinished tickets with unresolved deps", flags: :register_assignee_tag_flags)]
      def blocked : Int32
        register_assignee_tag_flags
        return 1 unless parser.parse!

        rows = @repository.blocked.select do |(ticket, _)|
          (@assignee_filter.empty? || ticket.assignee == @assignee_filter) &&
            (@tag_filter.empty? || ticket.has_tag?(@tag_filter))
        end

        rows.sort_by! { |(ticket, _)| {ticket.priority_i, ticket.id} }
        rows.each do |(ticket, blockers)|
          puts "%-8s [P%s][%s] - %s <- %s" % [ticket.id, display_priority(ticket), ticket.status, ticket.title, Format.new(blockers).bracket_list]
        end
        0
      end

      @[Register(usage: "closed [options]", summary: "List recently closed tickets (default 20, by mtime)", flags: :register_closed_flags)]
      def closed : Int32
        register_closed_flags
        return 1 unless parser.parse!

        rows = @repository.recent_by_mtime.select do |ticket|
          !ticket.id.empty? && {"closed", "done"}.includes?(ticket.status) &&
            (@assignee_filter.empty? || ticket.assignee == @assignee_filter) &&
            (@tag_filter.empty? || ticket.has_tag?(@tag_filter))
        end

        rows.first(@limit).each do |ticket|
          puts "%-8s [%s] - %s" % [ticket.id, ticket.status, ticket.title]
        end
        0
      end

      def register_assignee_tag_flags : Nil
        parser.flag("-a", "--assignee", desc: "Filter by assignee") { |v| @assignee_filter = v }
        parser.flag("-T", "--tag", desc: "Filter by tag") { |v| @tag_filter = v }
      end

      def register_closed_flags : Nil
        register_assignee_tag_flags
        parser.flag("--limit", desc: "Max tickets to show [default: 20]") { |v| @limit = v.to_i? || @limit }
      end

      private def list_by_status(statuses : Enumerable(String)) : Int32
        rows = @repository.all.select { |ticket| statuses.includes?(ticket.status) }
        print_rows(rows)
        0
      end

      private def print_rows(rows : Array(Ticket)) : Nil
        rows.sort_by!(&.sort_key)
        rows.each do |ticket|
          puts "%-8s [P%s][%s] - %s" % [ticket.id, display_priority(ticket), ticket.status, ticket.title]
        end
      end

      private def display_priority(ticket : Ticket) : String
        ticket.priority.empty? ? "2" : ticket.priority
      end
    end
  end
end
