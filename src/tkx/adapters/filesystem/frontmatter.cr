require "../../ticket"
require "./markdown_scan"

module Tkx::Adapters::Filesystem
  # Raw, line-oriented YAML-frontmatter surgery on ticket file text.
  #
  # Tickets use a deliberately tiny YAML dialect (flat `key: value` lines and
  # `key: [a, b, c]` flow arrays). Rather than round-tripping through a full
  # YAML (de)serializer -- which could reformat/reorder fields the user typed
  # by hand -- fields are read and rewritten as raw text, one line at a time,
  # mirroring the original sed/awk implementation exactly.
  class Frontmatter
    include MarkdownScan

    def initialize(@content : String)
    end

    # Returns the raw value text for `field`, searching the whole file (not just
    # the frontmatter block) for the first line starting with "field:", or nil.
    def get(field : String) : String?
      prefix = "#{field}:"
      @content.split('\n').each do |line|
        if line.starts_with?(prefix)
          return line[prefix.size..].lstrip(' ')
        end
      end
      nil
    end

    # Replaces the value of `field`, or inserts `field: value` right after the
    # opening "---" line if the field isn't present yet. No-op if the file has
    # no frontmatter delimiter at all.
    def set(field : String, value : String) : String
      lines = @content.split('\n')
      prefix = "#{field}:"

      idx = lines.index(&.starts_with?(prefix))
      if idx
        lines[idx] = "#{field}: #{value}"
        return lines.join('\n')
      end

      open_idx = lines.index("---")
      return @content unless open_idx

      lines.insert(open_idx + 1, "#{field}: #{value}")
      lines.join('\n')
    end

    # Every "key: value" line within the frontmatter block, in file order --
    # deliberately generic (unlike the typed accessors above) since `query`
    # dumps whatever fields a ticket happens to have.
    def raw_fields : Hash(String, String)
      fields = {} of String => String
      lines = @content.split('\n')
      flags = frontmatter_flags(lines)

      lines.each_with_index do |line, i|
        next if line == "---"
        next unless flags[i]
        next unless line =~ /^([A-Za-z][A-Za-z0-9_-]*):(.*)$/
        key = $1
        value = $2.strip
        value = Ticket.normalize_status(value) if key == "status"
        fields[key] = value
      end

      fields
    end

    # Builds the "---...---" frontmatter block for a brand-new ticket from
    # its Options -- the counterpart to #get/#set, but for content that
    # doesn't exist yet rather than content being read or rewritten.
    #
    # Builds fresh output rather than operating on @content, so like
    # .parse_array it stays a plain class method.
    def self.render(id : String, now : String, opts : Ticket::Options) : String
      lines = [] of String
      lines << "---"
      lines << "id: #{id}"
      lines << "status: open"
      lines << "deps: []"
      lines << "links: []"
      lines << "created: #{now}"
      lines << "type: #{opts.issue_type}"
      lines << "priority: #{opts.priority}"
      lines << "estimate: #{opts.estimate}" if opts.estimate
      lines << "assignee: #{opts.assignee}" unless opts.assignee.empty?
      lines << "external-ref: #{opts.external_ref}" unless opts.external_ref.empty?
      lines << "parent: #{opts.parent}" unless opts.parent.empty?
      lines << "tags: [#{opts.tags.gsub(",", ", ")}]" unless opts.tags.empty?
      lines << "---"
      lines.join("\n")
    end
  end
end
