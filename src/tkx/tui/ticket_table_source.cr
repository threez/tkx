require "tui"
require "../ticket_repository"
require "./ticket_style"

module Tkx::Tui
  # TableDataSource over every ticket on disk, adding a status-filter
  # dimension (cycled via App's own 'f' binding) alongside TableView's
  # built-in '/' substring filter and 's' sort-cycle. ArrayTableSource(T)
  # has no room for a second filter dimension, hence a hand-written
  # source instead of the DSL.
  class TicketTableSource < TUI::TableDataSource
    @all : Array(Tkx::Ticket)
    @filtered : Array(Tkx::Ticket)
    @sort_key : Symbol = :id

    # {label, statuses} per filter step, cycled via App's 'f' binding --
    # statuses nil means "All" (no filter). "Active" (everything not yet
    # done) comes first since it's the default selection: the common case
    # is wanting to see work that isn't done yet, not everything ever filed.
    STATUS_FILTERS = [
      {"Active", ["open", "ready", "in_progress", "review"]},
      {"backlog", ["open"]},
      {"ready", ["ready"]},
      {"in_progress", ["in_progress"]},
      {"review", ["review"]},
      {"done", ["closed"]},
      {"All", nil},
    ] of {String, Array(String)?}

    SORTERS = {
      :id       => ->(a : Tkx::Ticket, b : Tkx::Ticket) { a.id <=> b.id },
      :status   => ->(a : Tkx::Ticket, b : Tkx::Ticket) { a.status <=> b.status },
      :priority => ->(a : Tkx::Ticket, b : Tkx::Ticket) { a.priority_i <=> b.priority_i },
      :title    => ->(a : Tkx::Ticket, b : Tkx::Ticket) { a.title <=> b.title },
      :assignee => ->(a : Tkx::Ticket, b : Tkx::Ticket) { a.assignee <=> b.assignee },
      # ISO8601's zero-padded format sorts correctly as a plain string --
      # no parsing needed.
      :created => ->(a : Tkx::Ticket, b : Tkx::Ticket) { a.created <=> b.created },
    }

    def initialize(@repository : Tkx::TicketRepository)
      @all = load
      @filtered = @all
      @status_filter_index = 0
      @tag_filter = Set(String).new
      @type_filter = Set(String).new
      @assignee_filter = ""
    end

    # Re-reads every ticket from disk -- called after a create/delete/edit
    # so the list reflects whatever just changed.
    def refresh! : Nil
      @all = load
    end

    def columns : Array(TUI::TableColumn)
      [
        TUI::TableColumn.new(header("ID", :id), 8, 10),
        TUI::TableColumn.new(header("Status", :status), 8, 11),
        TUI::TableColumn.new(header("Pri", :priority), 4, 4, align: TUI::Align::Right),
        TUI::TableColumn.new(header("Type"), 6, 7),
        TUI::TableColumn.new(header("Assignee", :assignee), 9, 14),
        TUI::TableColumn.new(header("Created", :created), 10, 10),
        TUI::TableColumn.new(header("Title", :title), 12, 40, expand: true),
      ]
    end

    def row(index : Int32) : TUI::TableRow
      ticket = @filtered[index]
      style = TicketStyle.new(ticket)
      TUI::TableRow.new(cells: [
        TUI::Cell.new(ticket.id),
        TUI::Cell.new(ticket.status, style.status_style),
        TUI::Cell.new(ticket.priority.empty? ? "2" : ticket.priority, style.priority_style),
        TUI::Cell.new(ticket.type),
        TUI::Cell.new(ticket.assignee),
        TUI::Cell.new(created_date(ticket)),
        TUI::Cell.new(ticket.title),
      ])
    end

    # The currently-filtered row's underlying ticket -- mirrors
    # ArrayTableSource(T)#item_at.
    def item_at(index : Int32) : Tkx::Ticket
      @filtered[index]
    end

    def size : Int32
      @filtered.size
    end

    def title(filter : String, sort_key : Symbol) : String
      label = status_filter_label
      text = "Tickets"
      text += " [#{label}]" unless label == "All"
      text += " (#{@filtered.size})"
      text += " -- sort: #{sort_key}"
      text += " -- filter: #{filter}" unless filter.empty?
      text += " -- tags: #{@tag_filter.to_a.sort.join(',')}" unless @tag_filter.empty?
      text += " -- types: #{@type_filter.to_a.sort.join(',')}" unless @type_filter.empty?
      text += " -- assignee: #{@assignee_filter}" unless @assignee_filter.empty?
      text
    end

    def sort_keys : Array(Symbol)
      SORTERS.keys
    end

    def reload(filter : String, sort : Symbol) : Nil
      @sort_key = sort
      statuses = STATUS_FILTERS[@status_filter_index][1]
      needle = filter.downcase
      matches = @all.select do |ticket|
        next false if statuses && !statuses.includes?(ticket.status)
        next false unless @tag_filter.empty? || @tag_filter.subset_of?(ticket.tags.to_set)
        next false unless @type_filter.empty? || @type_filter.includes?(ticket.type)
        next false unless @assignee_filter.empty? || ticket.assignee == @assignee_filter
        next true if needle.empty?
        searchable(ticket).downcase.includes?(needle)
      end

      @filtered = if comparator = SORTERS[sort]?
                    matches.sort { |left, right| comparator.call(left, right) }
                  else
                    matches
                  end
    end

    def cycle_status_filter! : Nil
      @status_filter_index = (@status_filter_index + 1) % STATUS_FILTERS.size
    end

    def status_filter_label : String
      STATUS_FILTERS[@status_filter_index][0]
    end

    def tag_filter : Set(String)
      @tag_filter
    end

    def set_tag_filter!(tags : Set(String)) : Nil
      @tag_filter = tags
    end

    # Every distinct tag across all tickets (not just the currently
    # filtered subset) -- the option list for the tag-filter picker.
    def all_tags : Array(String)
      @all.flat_map(&.tags).uniq!.sort!
    end

    def type_filter : Set(String)
      @type_filter
    end

    def set_type_filter!(types : Set(String)) : Nil
      @type_filter = types
    end

    # Every distinct type actually in use across all tickets (not a fixed
    # list) -- mirrors #all_tags, so a type set by hand-editing the file or
    # via the CLI's free-form `-t`/`--type` (see Commands::Create) still
    # shows up as a selectable filter value, not just the TUI edit form's
    # own fixed TYPE_OPTIONS.
    def all_types : Array(String)
      @all.map(&.type).reject(&.empty?).uniq!.sort!
    end

    # "" means no assignee filter -- unlike #tag_filter/#type_filter
    # (multi-select sets), this is single-value: App's 'm' binding toggles
    # it between "" and the current git user (see Tkx::GitUser), there's
    # no picker UI for it.
    def assignee_filter : String
      @assignee_filter
    end

    def set_assignee_filter!(assignee : String) : Nil
      @assignee_filter = assignee
    end

    # Appends an ascending-sort marker to `label` when `key` is the
    # currently active sort column (every SORTERS comparator is
    # ascending-only, never toggled, so one marker meaning "sorted by
    # this" -- not a direction -- is all there is to show). `key` is nil
    # for columns that never appear in SORTERS (Type), which then never
    # get marked.
    private def header(label : String, key : Symbol? = nil) : String
      key && key == @sort_key ? "#{label}▲" : label
    end

    private def load : Array(Tkx::Ticket)
      @repository.all.reject(&.id.empty?)
    end

    private def searchable(t : Tkx::Ticket) : String
      "#{t.id} #{t.title} #{t.assignee} #{t.tags.join(' ')}"
    end

    # Just the date portion of the ISO8601 "created" timestamp, to keep
    # the table column compact -- the full timestamp is shown on the Show
    # screen instead. Guards a shorter/malformed value rather than
    # crashing on a slice out of bounds.
    private def created_date(t : Tkx::Ticket) : String
      t.created.size >= 10 ? t.created[0, 10] : t.created
    end
  end
end
