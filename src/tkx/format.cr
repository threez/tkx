module Tkx
  # Formats a list as "[a, b, c]" -- shared by the filesystem adapter
  # (writing deps/links/tags frontmatter fields) and CLI commands
  # (displaying deps/blockers lists), which happen to want the same
  # bracket-list shape.
  class Format
    def initialize(@items : Enumerable(String))
    end

    def bracket_list : String
      "[" + @items.join(", ") + "]"
    end
  end
end
