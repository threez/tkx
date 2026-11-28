require "./ticket"
require "./dependency_graph"

module Tkx
  # The port every command and TUI collaborator depends on for persistence
  # -- the facade between them and whatever concrete storage backend
  # actually holds tickets (see Tkx::Adapters::Filesystem for the only
  # implementation today).
  abstract class TicketRepository
    abstract def all : Array(Ticket)
    abstract def find(raw_id : String) : Ticket?
    abstract def find!(raw_id : String) : Ticket
    abstract def resolve_id(raw_id : String) : String
    abstract def create(opts : Ticket::Options) : Ticket
    abstract def save(ticket : Ticket) : Nil
    abstract def delete(id : String) : Nil
    abstract def index : Hash(String, Ticket)
    abstract def ready : Array(Ticket)
    abstract def blocked : Array({Ticket, Array(String)})
    abstract def recent_by_mtime(cap : Int32 = 100) : Array(Ticket)
    abstract def children_of(id : String) : Array(Ticket)
    abstract def blocking(id : String) : Array(Ticket)
    abstract def dependency_graph(exclude_closed : Bool = false) : DependencyGraph

    # A cheap token that changes whenever any stored ticket is added,
    # removed or modified -- compared across polls to decide whether the
    # TUI needs to reload, without loading and parsing every ticket.
    abstract def fingerprint : String

    # Escape hatch for `show`, which renders a ticket's own file verbatim
    # (byte-for-byte, including formatting/comments a strongly-typed model
    # can't carry) alongside typed cross-references to other tickets.
    abstract def raw_content(id : String) : String

    # Escape hatch for `edit`, which hands the ticket off to an external
    # editor process and therefore needs a real filesystem path.
    abstract def path_for(id : String) : String
  end
end
