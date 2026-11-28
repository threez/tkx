require "tui"
require "../ticket"
require "./ticket_style"

module Tkx::Tui
  # The ticket Show screen's side pane -- a Jira-style "Details" sidebar:
  # the ticket's own field metadata (Status/Priority/Type/Assignee/Created/
  # Tags) on top, followed by every related ticket grouped by relation kind
  # (Parent, Depends On, Blocking, Children, Linked) -- each row optionally
  # carrying the related ticket's id so DetailsPaneView's on_activate can
  # navigate straight to it. Deliberately shows every related ticket
  # regardless of status (unlike Repository#blocking/commands/show.cr's
  # Blockers section, which narrows to unresolved-only) -- this is a
  # browse-the-graph view, not an actionable-blocker list.
  class DetailsPaneSource < TUI::ListDataSource
    # `id` is nil for a details/section-header/separator row (never
    # selectable/navigable).
    record Row, id : String?, text : String

    @details_rows : Array(Row)
    @all_rows : Array(Row)
    @rows : Array(Row)

    def initialize(@ticket : Tkx::Ticket, @by_id : Hash(String, Tkx::Ticket))
      @details_rows = build_details_rows
      @all_rows = [] of Row
      build_all_rows
      @rows = @details_rows + @all_rows
    end

    def size : Int32
      @rows.size
    end

    def title(filter : String, sort_key : Symbol) : String
      filter.empty? ? "Details" : "Details -- filter: #{filter}"
    end

    def sort_keys : Array(Symbol)
      [] of Symbol
    end

    # The Details block (metadata) is never subject to the text filter --
    # only the relation sections below it narrow/widen.
    def reload(filter : String, sort : Symbol) : Nil
      relation_rows = filter.empty? ? @all_rows : filtered(filter.downcase)
      @rows = @details_rows + relation_rows
    end

    def row_at(index : Int32) : Row
      @rows[index]
    end

    private def build_details_rows : Array(Row)
      style = TicketStyle.new(@ticket)
      priority = @ticket.priority.empty? ? "2" : @ticket.priority

      rows = [] of Row
      rows << Row.new(nil, labeled("Status", TUI::Term.apply(style.status_style, @ticket.status)))
      rows << Row.new(nil, labeled("Priority", TUI::Term.apply(style.priority_style, priority)))
      rows << Row.new(nil, labeled("Type", @ticket.type))
      rows << Row.new(nil, labeled("Assignee", @ticket.assignee))
      rows << Row.new(nil, labeled("Created", @ticket.created))
      @ticket.estimate.try { |points| rows << Row.new(nil, labeled("Estimate", "#{points} pts")) }
      rows << Row.new(nil, labeled("Tags", @ticket.tags.join(", "))) unless @ticket.tags.empty?
      rows << Row.new(nil, "")
      rows
    end

    private def labeled(label : String, value : String) : String
      "#{TUI::Term.apply(TUI::Style.new(bold: true), "#{label}:")} #{value}"
    end

    private def build_all_rows : Nil
      parent_ids = if (pid = @ticket.parent) && !pid.empty?
                     [pid]
                   else
                     [] of String
                   end
      blocking_ids = @by_id.values.select(&.deps.includes?(@ticket.id)).map(&.id).sort!
      children_ids = @by_id.values.select { |ticket| ticket.parent == @ticket.id }.map(&.id).sort!

      add_section("Parent", parent_ids)
      add_section("Depends On", @ticket.deps)
      add_section("Blocking", blocking_ids)
      add_section("Children", children_ids)
      add_section("Linked", @ticket.links)
    end

    private def add_section(label : String, ids : Array(String)) : Nil
      return if ids.empty?
      @all_rows << Row.new(nil, "") unless @all_rows.empty?
      @all_rows << Row.new(nil, TUI::Term.apply(TUI::Style.new(bold: true), header_text(label, ids)))
      ids.each do |id|
        t = @by_id[id]?
        @all_rows << Row.new(id, "  #{id} [#{status_badge(t)}] #{t.try(&.title)}")
      end
    end

    # "Children" gets a closed/total progress count instead of a plain
    # size, mirroring Jira's sub-task progress -- every other section just
    # shows how many related tickets it has.
    private def header_text(label : String, ids : Array(String)) : String
      return "#{label} (#{ids.size})" unless label == "Children"

      closed = ids.count { |id| @by_id[id]?.try(&.status) == "closed" }
      "#{label} (#{closed}/#{ids.size} closed)"
    end

    private def status_badge(ticket : Tkx::Ticket?) : String
      return "" unless ticket
      TUI::Term.apply(TicketStyle.new(ticket).status_style, ticket.status)
    end

    # Narrows to child rows whose text matches `needle`, keeping a
    # section's header only when at least one of its children still
    # matches. Blank separator rows are dropped along with their section
    # when nothing under it survives, and re-inserted between whichever
    # sections remain.
    private def filtered(needle : String) : Array(Row)
      sections = [] of Array(Row)
      current = [] of Row

      @all_rows.each do |row|
        if row.id.nil? && !row.text.empty?
          current = [row]
          sections << current
        elsif row.id.nil?
          next
        else
          current << row if row.text.downcase.includes?(needle)
        end
      end

      matching = sections.select { |section| section.size > 1 }
      result = [] of Row
      matching.each_with_index do |section, i|
        result << Row.new(nil, "") unless i == 0
        result.concat(section)
      end
      result
    end
  end

  class DetailsPaneView < TUI::ListView
    def initialize(@details_source : DetailsPaneSource)
      super(@details_source)
    end

    def row_content(index : Int32) : String
      @details_source.row_at(index).text
    end
  end
end
