require "tui"
require "../ticket"
require "../ticket_repository"
require "./standard_scroll_keys"

module Tkx::Tui
  # Cursor-navigable Scrollable over a ticket's parsed "## Notes" entries
  # -- Up/Down move a selection cursor between notes (not raw render
  # lines), so App's edit/delete-note actions know which one to act on
  # (see #selected_note/#selected_index). Adding, editing, and deleting a
  # note all happen out-of-band (see NoteDraft/NoteEditDraft/App) --
  # #reload just re-reads the file so the change shows up immediately.
  class CommentsView
    include TUI::Scrollable
    include StandardScrollKeys

    # Applied to the selected note's timestamp line. One style, not a
    # focused/unfocused pair like ListView's, because Window (unlike
    # SplitWindow) never calls Scrollable#focus_if on its content -- with
    # only one pane, plain Window has no way to tell this class whether
    # HSplit's Tab has actually given it keyboard focus, so the selection
    # is always shown the same way regardless. Reverse video (mirrors
    # ListView#cursor_focused_style) rather than plain bold -- #render_content
    # already pads the row to the full buffer width before applying this,
    # so reverse highlights the entire line, not just the visible text,
    # which reads far more clearly than a bold-only cue.
    property cursor_style : TUI::Style = TUI::Style.new(reverse: true)

    def initialize(@repository : Tkx::TicketRepository, @ticket_id : String)
      @notes = [] of Tkx::Ticket::Note
      @cursor = 0
      reload
    end

    def reload : Nil
      @notes = @repository.find!(@ticket_id).notes
      @cursor = @cursor.clamp(0, [@notes.size - 1, 0].max)
    end

    def selected_note : Tkx::Ticket::Note?
      @notes[@cursor]?
    end

    def selected_index : Int32?
      @cursor if @notes.size > 0
    end

    def content_size : Int32
      render_rows.size
    end

    def title : String
      "Comments (#{@notes.size})"
    end

    def render_content(buffer : TUI::Buffer, scroll : TUI::ScrollControl) : Nil
      rows = render_rows
      rows.each_with_index do |row, i|
        next if i < scroll.offset
        y = i - scroll.offset
        break if y >= buffer.height

        fitted = TUI::Term.fit(row[:text], buffer.width)
        if row[:cursor]
          buffer.set(y, 0, TUI::Term.overlay(fitted, TUI::Term.escape(cursor_style)))
        else
          buffer.set(y, 0, fitted)
        end
      end
    end

    def handle_key(ev : TUI::KeyEvent, scroll : TUI::ScrollControl) : Bool
      case ev.key
      when TUI::Key::Up
        if @cursor > 0
          @cursor -= 1
          scroll.reveal(note_header_row(@cursor))
        end
        true
      when TUI::Key::Down
        if @cursor < @notes.size - 1
          @cursor += 1
          scroll.reveal(note_header_row(@cursor))
        end
        true
      else
        handle_standard_scroll_key(ev, scroll)
      end
    end

    def status_hint : String
      " ↑↓:select  PgUp/PgDn:scroll"
    end

    # `text`/`cursor` per rendered line, alongside the render row index
    # each note's own timestamp line lands on -- computed together so
    # #render_rows and #note_header_row can never drift out of sync with
    # each other.
    private def layout : {rows: Array({text: String, cursor: Bool}), offsets: Array(Int32)}
      if @notes.empty?
        return {rows: [{text: "(no comments yet -- press 'a' to add one)", cursor: false}], offsets: [] of Int32}
      end

      rows = [] of {text: String, cursor: Bool}
      offsets = [] of Int32
      @notes.each_with_index do |note, i|
        offsets << rows.size
        rows << {text: note.timestamp, cursor: i == @cursor}
        note.body.split('\n').each { |line| rows << {text: "  #{line}", cursor: false} }
        rows << {text: "", cursor: false} unless i == @notes.size - 1
      end
      {rows: rows, offsets: offsets}
    end

    private def render_rows : Array({text: String, cursor: Bool})
      layout[:rows]
    end

    private def note_header_row(index : Int32) : Int32
      layout[:offsets][index]
    end
  end
end
