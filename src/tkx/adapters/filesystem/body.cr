require "../../ticket"
require "./line_utils"
require "./markdown_scan"

module Tkx::Adapters::Filesystem
  # Raw, line-oriented surgery on a ticket's markdown BODY text (everything
  # after the closing frontmatter "---"): the "# Title" heading and the
  # full body (every section, minus "## Notes", which Comments owns
  # exclusively). The counterpart to Frontmatter, which only ever touches
  # the YAML block.
  class Body
    include LineUtils
    include MarkdownScan

    def initialize(@content : String)
    end

    # Builds the body text for a brand-new ticket: the "# Title" line
    # followed by the Description/Design/Acceptance Criteria sections that
    # have content -- the counterpart to #full_body/#set_full_body, but for
    # content that doesn't exist yet.
    #
    # Builds fresh output rather than operating on @content, so it stays a
    # plain class method (mirrors Frontmatter.render).
    def self.render(title : String, opts : Ticket::Options) : String
      lines = [] of String
      lines << "# #{title}"
      lines << ""

      unless opts.description.empty?
        lines << opts.description
        lines << ""
      end

      unless opts.design.empty?
        lines << "## Design"
        lines << ""
        lines << opts.design
        lines << ""
      end

      unless opts.acceptance.empty?
        lines << "## Acceptance Criteria"
        lines << ""
        lines << opts.acceptance
        lines << ""
      end

      lines.join("\n")
    end

    # The "# Title" line's text, or "" if the file has no such line.
    def title : String
      lines = @content.split('\n')
      idx = title_line_index(lines)
      idx ? lines[idx][2..] : ""
    end

    # Replaces the "# Title" line's text, or no-ops if the file has no such
    # line (mirrors Frontmatter#set's "no-op if the anchor is missing").
    # ameba:disable Naming/AccessorMethodName
    def set_title(title : String) : String
      lines = @content.split('\n')
      idx = title_line_index(lines)
      return @content unless idx

      lines[idx] = "# #{title}"
      lines.join('\n')
    end

    # Everything between the title line and end of file, with the
    # "## Notes" section excised WHEREVER it falls -- real-world tickets
    # don't always keep "## Notes" last (content can follow it, e.g.
    # "## Research Tasks"), so this can't just truncate at "## Notes" --
    # doing that would silently drop everything after it. "## Notes"
    # itself is excluded because Comments owns that section exclusively
    # (see Comments#parse/#set_notes) -- callers that want the structured
    # note list render it separately rather than as part of this raw text.
    def full_body : String
      lines = @content.split('\n')
      idx = title_line_index(lines)
      return "" unless idx

      trim_blank(without_notes(lines[(idx + 1)..])).join('\n')
    end

    # Replaces that same span (see #full_body). Since "## Notes" isn't
    # always at the end, "everything except Notes" isn't necessarily one
    # contiguous run in the file -- so this always re-lands the (untouched)
    # Notes section, if any, after the newly-set body, moving it back to
    # the end of the document if it wasn't already there. That matches
    # where Comments#set_notes/Ticket#add_note always keep it going
    # forward, so a ticket only ever needs this repositioning once. No-ops
    # if the file has no title line to anchor against.
    # ameba:disable Naming/AccessorMethodName
    def set_full_body(body : String) : String
      lines = @content.split('\n')
      idx = title_line_index(lines)
      return @content unless idx

      rest = lines[(idx + 1)..]
      notes = notes_section(rest)
      replacement = body.strip.empty? ? [] of String : [""] + body.split('\n')

      result = lines[0..idx] + replacement
      result += [""] + notes if notes
      result.join('\n').rstrip + "\n"
    end

    # The first line starting with "# " (not "## ") outside the
    # frontmatter block -- the same scan Ticket#title uses to find the
    # title.
    private def title_line_index(lines : Array(String)) : Int32?
      flags = frontmatter_flags(lines)
      lines.each_with_index do |line, i|
        next if line == "---"
        next if flags[i]
        return i if line.starts_with?("# ")
      end
      nil
    end

    # `lines` (already relative to just after the title) with its
    # "## Notes" section, if any, cut out -- whatever came after Notes in
    # the original file (e.g. a later "## Research Tasks") is preserved,
    # just pulled up to where Notes used to be.
    private def without_notes(lines : Array(String)) : Array(String)
      bounds = notes_bounds(lines)
      return lines unless bounds

      start, finish = bounds
      trim_trailing_blank(lines[0...start]) + lines[finish..]
    end

    # The exact lines of the "## Notes" section (header through, but not
    # including, whatever "## " section follows it, or end of file),
    # trimmed of its own leading/trailing blank lines -- or nil if the
    # ticket has no Notes section at all.
    private def notes_section(lines : Array(String)) : Array(String)?
      bounds = notes_bounds(lines)
      return nil unless bounds

      start, finish = bounds
      trim_blank(lines[start...finish])
    end

    private def notes_bounds(lines : Array(String)) : {Int32, Int32}?
      section_bounds(lines, "## Notes")
    end
  end
end
