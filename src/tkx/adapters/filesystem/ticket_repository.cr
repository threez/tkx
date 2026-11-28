require "./ticket_document"
require "../../ticket_repository"
require "../../errors"

module Tkx::Adapters::Filesystem
  # Loads, resolves, and queries every ticket file under a ".tickets"
  # directory, translating to/from the plain Tkx::Ticket domain model via
  # TicketDocument. The only concrete Tkx::TicketRepository today.
  class TicketRepository < Tkx::TicketRepository
    def initialize(@tickets_dir : String)
    end

    def self.init(tickets_dir : String) : TicketRepository
      Dir.mkdir_p(tickets_dir)
      new(tickets_dir)
    end

    def tickets_dir : String
      @tickets_dir
    end

    # All ticket files in the directory, sorted by filename for stable,
    # predictable output.
    def paths : Array(String)
      Dir.glob(File.join(@tickets_dir, "*.md")).sort
    end

    # Every ticket file's name, mtime and size, so adding, deleting or
    # editing any file (by this process or another, e.g. an agent using
    # the CLI) changes the result, while a poll costs only a glob and a
    # stat per file.
    def fingerprint : String
      paths.map do |path|
        info = File.info?(path)
        "#{File.basename(path)}:#{info.try(&.modification_time.to_unix_ns)}:#{info.try(&.size)}"
      end.join('|')
    end

    # Fresh Dir.glob + load every call -- always reflects whatever's on
    # disk right now.
    def all : Array(Ticket)
      paths.compact_map { |path| load(path) rescue nil }
    end

    def find(raw_id : String) : Ticket?
      find!(raw_id)
    rescue TicketNotFound | AmbiguousTicketId
      nil
    end

    def find!(raw_id : String) : Ticket
      load(resolve_path(raw_id))
    end

    def resolve_id(raw_id : String) : String
      File.basename(resolve_path(raw_id), ".md")
    end

    def path_for(id : String) : String
      resolve_path(id)
    end

    def raw_content(id : String) : String
      File.read(resolve_path(id))
    end

    # Resolves a (possibly partial) ID to a ticket file path. Exact
    # "<id>.md" matches win outright; otherwise falls back to a substring
    # match against every "*.md" filename, erroring if that's ambiguous
    # or empty.
    def resolve_path(raw_id : String) : String
      id = raw_id.strip
      exact = File.join(@tickets_dir, "#{id}.md")
      return exact if File.file?(exact)

      matches = paths.select { |path| File.basename(path).includes?(id) }

      case matches.size
      when 0 then raise TicketNotFound.new(id)
      when 1 then matches.first
      else        raise AmbiguousTicketId.new(id)
      end
    end

    def create(opts : Ticket::Options) : Ticket
      Dir.mkdir_p(@tickets_dir)
      id = Ticket.generate_id
      path = File.join(@tickets_dir, "#{id}.md")
      document = TicketDocument.render(id, Ticket.iso_date, opts)
      File.write(path, document.content)
      document.to_model
    end

    # Re-reads the ticket's file fresh from disk as the surgery base, then
    # applies every field of `ticket` on top of it -- any field the caller
    # didn't touch this session reflects whatever's on disk right now.
    def save(ticket : Ticket) : Nil
      path = resolve_path(ticket.id)
      document = load_document(path)
      File.write(path, document.apply(ticket))
    end

    def delete(id : String) : Nil
      File.delete(resolve_path(id))
    end

    def index : Hash(String, Ticket)
      by_id = {} of String => Ticket
      all.each { |ticket| by_id[ticket.id] = ticket unless ticket.id.empty? }
      by_id
    end

    def ready : Array(Ticket)
      by_id = index
      by_id.values.select do |ticket|
        ticket.status != "closed" &&
          ticket.deps.all? { |dep_id| by_id[dep_id]?.try(&.status) == "closed" }
      end
    end

    def blocked : Array({Ticket, Array(String)})
      by_id = index
      rows = [] of {Ticket, Array(String)}
      by_id.each_value do |ticket|
        next if ticket.status == "closed"
        next if ticket.deps.empty?
        blockers = ticket.deps.select { |dep_id| by_id[dep_id]?.try(&.status) != "closed" }
        rows << {ticket, blockers} unless blockers.empty?
      end
      rows
    end

    # The most recently modified tickets (by mtime, capped at `cap`),
    # regardless of status -- callers filter further (e.g. `closed`
    # narrows to closed/done tickets and applies assignee/tag filters
    # before its own display limit).
    def recent_by_mtime(cap : Int32 = 100) : Array(Ticket)
      recent_paths = paths.sort_by { |path| File.info(path).modification_time }.reverse!.first(cap)
      recent_paths.compact_map { |path| load(path) rescue nil }
    end

    def children_of(id : String) : Array(Ticket)
      all.select { |ticket| ticket.parent == id }.sort_by!(&.id)
    end

    def blocking(id : String) : Array(Ticket)
      all.select { |ticket| ticket.status != "closed" && ticket.deps.includes?(id) }.sort_by!(&.id)
    end

    def dependency_graph(exclude_closed : Bool = false) : DependencyGraph
      tickets = all.reject(&.id.empty?)
      tickets = tickets.reject { |ticket| ticket.status == "closed" } if exclude_closed
      DependencyGraph.new(tickets)
    end

    private def load(path : String) : Ticket
      load_document(path).to_model
    end

    private def load_document(path : String) : TicketDocument
      TicketDocument.new(File.read(path))
    end
  end
end
