require "tui"
require "./ticket_table_source"

module Tkx::Tui
  # The ticket list's table, with a reload that keeps the cursor on the same
  # ticket. A plain TUI::ListView#reload always jumps back to the first row,
  # which is fine after changing a filter but would yank the selection away
  # on every manual or automatic refresh.
  class RefreshableTable < TUI::TableView
    def initialize(@ticket_source : TicketTableSource)
      super(@ticket_source)
    end

    # Reloads the rows, then puts the cursor back on the previously selected
    # ticket if it is still listed (wherever it moved to), otherwise on the
    # same row position, clamped to the new size.
    def reload_keeping_selection : Nil
      previous = @cursor
      id = selected_index.try { |index| @ticket_source.item_at(index).id }
      reload

      moved = id && (0...@ticket_source.size).find { |index| @ticket_source.item_at(index).id == id }
      @cursor = moved || previous.clamp(0, Math.max(@ticket_source.size - 1, 0))
    end
  end
end
