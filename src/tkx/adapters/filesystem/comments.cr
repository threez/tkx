require "../../ticket"
require "./line_utils"
require "./markdown_scan"

module Tkx::Adapters::Filesystem
  # Parses the "## Notes" section Ticket#add_note writes: a
  # "**<ISO8601 timestamp>**" line per note, followed by a blank line and
  # the note's (possibly multi-line) body text, repeated until the next
  # "## " section or end of file. Operates on Tkx::Ticket::Note, the
  # domain value type. A note body line that itself starts with "## " is
  # backslash-escaped on write and unescaped on read (see
  # #escape_heading_lookalike/#unescape_heading_lookalike) so it can never
  # be mistaken for that same section-ending boundary.
  class Comments
    include LineUtils
    include MarkdownScan

    TIMESTAMP_LINE = /^\*\*(.+)\*\*$/

    def initialize(@content : String)
    end

    def parse : Array(Ticket::Note)
      lines = @content.split('\n')
      bounds = section_bounds(lines, "## Notes")
      return [] of Ticket::Note unless bounds

      start, finish = bounds
      section = lines[(start + 1)...finish]

      notes = [] of Ticket::Note
      timestamp = nil.as(String?)
      body_lines = [] of String

      section.each do |line|
        if m = line.match(TIMESTAMP_LINE)
          notes << Ticket::Note.new(timestamp, trim_blank(body_lines).join('\n')) if timestamp
          timestamp = m[1]
          body_lines = [] of String
        else
          body_lines << unescape_heading_lookalike(line)
        end
      end
      notes << Ticket::Note.new(timestamp, trim_blank(body_lines).join('\n')) if timestamp

      notes
    end

    # Rewrites the "## Notes" section to contain exactly `notes`, in
    # order -- Ticket#add_note only ever adds one note, so editing
    # or deleting an existing one (see the TUI's note edit/delete
    # actions) goes through here instead: reparse the whole section,
    # mutate the in-memory array, then rewrite the section from scratch.
    # Removes the "## Notes" header entirely once `notes` is empty rather
    # than leaving a dangling empty section; adds a fresh header if none
    # existed yet and `notes` is non-empty (mirroring
    # Ticket#add_note's own "needs_header" check).
    # ameba:disable Naming/AccessorMethodName
    def set_notes(notes : Array(Ticket::Note)) : String
      lines = @content.split('\n')
      bounds = section_bounds(lines, "## Notes")

      result =
        if bounds.nil?
          notes.empty? ? lines : trim_trailing_blank(lines) + ["", "## Notes", ""] + render_lines(notes)
        else
          idx, finish = bounds
          before = trim_trailing_blank(lines[0...idx])
          after = lines[finish..]
          notes.empty? ? before + after : before + ["", "## Notes", ""] + render_lines(notes) + after
        end

      result.join('\n').rstrip + "\n"
    end

    # Same per-note "**timestamp**\n\nbody\n" shape Ticket#add_note
    # writes, laid out as an array of lines (a blank line between notes,
    # none trailing) rather than a raw string, so callers can splice it
    # into a line array without a separate re-split.
    private def render_lines(notes : Array(Ticket::Note)) : Array(String)
      lines = [] of String
      notes.each_with_index do |note, i|
        lines << "**#{note.timestamp}**"
        lines << ""
        lines.concat(note.body.split('\n').map { |line| escape_heading_lookalike(line) })
        lines << "" unless i == notes.size - 1
      end
      lines
    end

    # A note's own free-form text can legitimately contain a line starting
    # with "## " (e.g. a pasted snippet) -- without escaping it, that line
    # would be indistinguishable from a real "## "-prefixed section header
    # to #section_bounds (MarkdownScan), truncating the note and leaking
    # everything from that line onward into Body#full_body instead.
    # Backslash-escaping mirrors CommonMark's own convention for keeping a
    # literal "#" from starting an ATX heading.
    private def escape_heading_lookalike(line : String) : String
      line.starts_with?("## ") ? "\\#{line}" : line
    end

    private def unescape_heading_lookalike(line : String) : String
      line.starts_with?("\\## ") ? line[1..] : line
    end
  end
end
