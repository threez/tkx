require "tui"
require "../ticket"
require "./standard_scroll_keys"

module Tkx::Tui
  # Read-only, genuinely scrollable view of an entire ticket's body and
  # comments, in one continuous scroll (comments below the body, not a
  # separate pane) -- the whole-ticket generalization of what used to be
  # DescriptionShowView for just the description field. "Body" here is
  # Ticket#body (every section except "## Notes", which renders separately
  # as structured comments below), not just the untitled intro paragraph
  # Ticket#description covers. Field metadata (Status/Priority/Type/etc.)
  # lives in the Show screen's DetailsPaneView sidebar instead of here --
  # this view is purely the Jira-style "Description + Activity" center
  # column.
  #
  # Body and comments are real Markdown (that's the ticket file format),
  # so both are run through TUI::Markdown::Parser/Layout -- the same
  # engine TUI::MarkdownView itself uses -- rather than wrapped as plain
  # text; headings, emphasis, lists, and tables in a ticket's body render
  # properly.
  #
  # Takes a proc (not a static ticket) so it always reflects the current
  # value -- this stays alive underneath the "edit" screen on the nav
  # stack and must show whatever was just saved once popped back to.
  class TicketShowView
    include TUI::Scrollable
    include StandardScrollKeys

    def initialize(@ticket_proc : -> Tkx::Ticket)
      @rows = [] of {text: String, kind: Symbol}
      @rows_width = 0
      @source_key = ""
    end

    def content_size : Int32
      @rows.size
    end

    def title : String
      ticket = @ticket_proc.call
      "#{ticket.id}: #{ticket.title}"
    end

    # Mirrors MarkdownView#render_content -- content_size has no buffer
    # to lay markdown out against, only render_content does. Re-lays-out
    # whenever the underlying fields or the available width change.
    def render_content(buffer : TUI::Buffer, scroll : TUI::ScrollControl) : Nil
      rebuild(buffer.width)

      @rows.each_with_index do |row, i|
        next if i < scroll.offset
        y = i - scroll.offset
        break if y >= buffer.height

        # :styled rows already carry their own per-segment escape codes
        # (markdown's inline styling) -- width-fit rather than char-slice
        # so escape sequences never get cut mid-sequence.
        buffer.set(y, 0, TUI::Term.fit(row[:text], buffer.width))
      end
    end

    def handle_key(ev : TUI::KeyEvent, scroll : TUI::ScrollControl) : Bool
      case ev.key
      when TUI::Key::Up   then scroll.up; true
      when TUI::Key::Down then scroll.down(total: content_size); true
      else
        handle_standard_scroll_key(ev, scroll)
      end
    end

    def status_hint : String
      " ↑↓/PgUp/PgDn:scroll"
    end

    private def rebuild(width : Int32) : Nil
      ticket = @ticket_proc.call
      key = source_key(ticket)
      return if width == @rows_width && key == @source_key

      @rows_width = width
      @source_key = key
      rows = markdown_rows(ticket, width)
      @rows = rows.empty? ? [{text: "", kind: :plain}] : rows
    end

    private def source_key(ticket : Tkx::Ticket) : String
      notes_key = ticket.notes.join("|") { |note| "#{note.timestamp}\n#{note.body}" }
      "#{ticket.body}|#{notes_key}"
    end

    # Body then comments, laid out through the real Markdown engine as
    # one document -- comments come after the body's own sections in
    # heading-number order, exactly where "## Notes" would sit in the
    # underlying file.
    private def markdown_rows(ticket : Tkx::Ticket, width : Int32) : Array({text: String, kind: Symbol})
      blocks = TUI::Markdown::Parser.parse(document_markdown(ticket))
      layout = TUI::Markdown::Layout.layout(blocks, width)
      layout.map { |row| {text: row.join { |run| TUI::Term.apply(run.style, run.text) }, kind: :styled} }
    end

    private def document_markdown(ticket : Tkx::Ticket) : String
      # Reverse chronological -- Ticket#notes is file order (oldest
      # first, since new notes are appended), but readers care about the
      # newest comment first.
      notes = ticket.notes.reverse

      String.build do |io|
        io << ticket.body
        io << "\n\n## Comments (#{notes.size})\n\n"
        if notes.empty?
          io << "(no comments yet)\n"
        else
          notes.each do |note|
            io << "**#{note.timestamp}**\n\n"
            io << note.body
            io << "\n\n"
          end
        end
      end
    end
  end
end
