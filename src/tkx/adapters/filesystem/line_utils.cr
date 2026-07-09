module Tkx::Adapters::Filesystem
  # Shared line-array trimming helpers used by both Body and Comments.
  module LineUtils
    private def trim_trailing_blank(lines : Array(String)) : Array(String)
      lines = lines.dup
      while lines.last? == ""
        lines.pop
      end
      lines
    end

    private def trim_blank(lines : Array(String)) : Array(String)
      lines.skip_while(&.strip.empty?).reverse.skip_while(&.strip.empty?).reverse
    end
  end
end
