module Tkx
  # A ticket: the plain in-memory domain model. Carries no knowledge of
  # where it's persisted or how -- see Tkx::TicketRepository (the port)
  # and Tkx::Adapters::Filesystem (the adapter that translates this to
  # and from on-disk markdown+frontmatter files).
  class Ticket
    # Legacy/foreign status values that get normalized to a canonical one on
    # read (e.g. tickets written by tooling that used "done" instead of
    # tkx's "closed"). Anything not in this table passes through unchanged.
    STATUS_ALIASES = {"done" => "closed", "backlog" => "open"}

    # Board phases in lifecycle order. The stored status stays backward
    # compatible ("open" is the backlog, "closed" is done); the label is
    # what the board and CLI show.
    PHASES = {
      {"open", "backlog"},
      {"ready", "ready"},
      {"in_progress", "in_progress"},
      {"review", "review"},
      {"closed", "done"},
    }

    # Every status value a ticket may carry.
    STATUSES = PHASES.map(&.first)

    # Allowed story-point estimates (Fibonacci).
    ESTIMATES = {1, 2, 3, 5, 8, 13}

    def self.normalize_status(raw : String) : String
      STATUS_ALIASES.fetch(raw, raw)
    end

    # Human label for a stored status ("open" -> "backlog").
    def self.phase_label(status : String) : String
      PHASES.find { |(value, _)| value == status }.try(&.last) || status
    end

    def self.iso_date(time : Time = Time.utc) : String
      time.to_utc.to_s("%Y-%m-%dT%H:%M:%SZ")
    end

    ID_ALPHABET = "abcdefghijklmnopqrstuvwxyz0123456789"

    # Directory-name + random-suffix ID, matching the original's scheme:
    # first letter of each hyphen/underscore-separated segment of the cwd's
    # basename, falling back to the first 3 characters for single-segment
    # names, followed by a 4-character lowercase alphanumeric suffix.
    def self.generate_id : String
      dir_name = File.basename(Dir.current)
      "#{prefix_for(dir_name)}-#{random_suffix(4)}"
    end

    private def self.prefix_for(dir_name : String) : String
      words = dir_name.gsub(/[-_]/, " ").split(' ').reject(&.empty?)
      prefix = words.map { |word| word[0] }.join
      prefix.size < 2 ? dir_name[0, Math.min(3, dir_name.size)] : prefix
    end

    private def self.random_suffix(len : Int32) : String
      String.build do |io|
        len.times { io << ID_ALPHABET[Random.rand(ID_ALPHABET.size)] }
      end
    end

    def self.parse_array(raw : String?) : Array(String)
      return [] of String unless raw
      inner = raw.strip
      inner = inner[1..-2] if inner.starts_with?('[') && inner.ends_with?(']')
      split_top_level(inner).map(&.strip.strip("[]")).reject(&.empty?)
    end

    private def self.split_top_level(s : String) : Array(String)
      parts = [] of String
      depth = 0
      current = String::Builder.new

      s.each_char do |char|
        case char
        when '['
          depth += 1
          current << char
        when ']'
          depth -= 1
          current << char
        when ','
          if depth <= 0
            parts << current.to_s
            current = String::Builder.new
          else
            current << char
          end
        else
          current << char
        end
      end
      parts << current.to_s

      parts
    end

    property id : String
    property status : String
    property title : String
    property body : String
    property deps : Array(String)
    property links : Array(String)
    property priority : String
    property assignee : String
    property tags : Array(String)
    property parent : String?
    property external_ref : String
    property type : String
    property notes : Array(Note)
    property raw_fields : Hash(String, String)
    property created : String
    property estimate : Int32?
    property rank : Int32?

    def initialize(
      @id : String,
      @status : String,
      @title : String,
      @body : String,
      @deps : Array(String),
      @links : Array(String),
      @priority : String,
      @assignee : String,
      @tags : Array(String),
      @parent : String?,
      @external_ref : String,
      @type : String,
      @notes : Array(Note),
      @raw_fields : Hash(String, String),
      @created : String,
      @estimate : Int32? = nil,
      @rank : Int32? = nil,
    )
    end

    def priority_i : Int32
      priority.to_i? || 2
    end

    # Board/list ordering key: manual rank first (unranked last), then
    # priority, then id.
    def sort_key : {Int32, Int32, String}
      {rank || Int32::MAX, priority_i, id}
    end

    def has_tag?(tag : String) : Bool
      tags.includes?(tag)
    end

    def add_dep(dep_id : String) : Bool
      return false if deps.includes?(dep_id)
      @deps = deps + [dep_id]
      true
    end

    def remove_dep(dep_id : String) : Bool
      return false unless deps.includes?(dep_id)
      @deps = deps - [dep_id]
      true
    end

    def add_link(other_id : String) : Bool
      return false if links.includes?(other_id)
      @links = links + [other_id]
      true
    end

    def remove_link(other_id : String) : Bool
      return false unless links.includes?(other_id)
      @links = links - [other_id]
      true
    end

    # Appends a timestamped note -- the single code path for adding a note,
    # used by both the CLI and the TUI.
    def add_note(body : String, timestamp : String = Ticket.iso_date) : Nil
      @notes = notes + [Note.new(timestamp, body)]
    end

    record Note, timestamp : String, body : String

    class Options
      property title = ""
      property description = ""
      property design = ""
      property acceptance = ""
      property priority = "2"
      property issue_type = "task"
      property assignee = ""
      property external_ref = ""
      property parent = ""
      property tags = ""
      property estimate : Int32? = nil
    end
  end
end
