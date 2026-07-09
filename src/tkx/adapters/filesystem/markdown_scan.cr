module Tkx::Adapters::Filesystem
  # Shared low-level scans over a ticket file's line array, used by Body,
  # Comments, and Frontmatter -- each of those otherwise re-derives one of
  # these primitives independently.
  module MarkdownScan
    # Finds the line matching `header` (by stripped equality), and the index
    # of the next "## "-prefixed line after it (or lines.size if none) --
    # the "## Notes" section boundary Body and Comments both need. Returns
    # {start, finish} (finish exclusive), or nil if `header` isn't present.
    private def section_bounds(lines : Array(String), header : String) : {Int32, Int32}?
      idx = lines.index { |line| line.strip == header }
      return nil unless idx

      rest = lines[(idx + 1)..]
      rel_end = rest.index(&.starts_with?("## "))
      finish = rel_end ? idx + 1 + rel_end : lines.size
      {idx, finish}
    end

    # Whether each line in `lines` falls inside a "---"/"---" frontmatter
    # block -- the toggle scan Frontmatter#raw_fields and Body#title_line_index
    # both need to skip (or restrict to) the frontmatter block.
    private def frontmatter_flags(lines : Array(String)) : Array(Bool)
      flags = Array(Bool).new(lines.size, false)
      in_front = false
      lines.each_with_index do |line, i|
        if line == "---"
          in_front = !in_front
          next
        end
        flags[i] = in_front
      end
      flags
    end
  end
end
