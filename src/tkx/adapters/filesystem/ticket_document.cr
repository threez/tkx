require "./frontmatter"
require "./body"
require "./comments"
require "../../format"
require "../../ticket"

module Tkx::Adapters::Filesystem
  # A ticket file's disk persistence object (DPO): the raw markdown text,
  # plus the sole translation between that text and the plain in-memory
  # Tkx::Ticket domain model. This is where "on disk" and "in memory" meet
  # -- nothing else in the adapter (or anywhere else) parses or renders
  # ticket text directly.
  class TicketDocument
    def initialize(@content : String)
    end

    # Builds the initial file text for a brand-new ticket from its Options.
    def self.render(id : String, now : String, opts : Ticket::Options) : TicketDocument
      content = Frontmatter.render(id, now, opts) + "\n" + Body.render(opts.title.empty? ? "Untitled" : opts.title, opts) + "\n"
      new(content)
    end

    def content : String
      @content
    end

    # Translates this document's raw text into a plain domain Ticket.
    def to_model : Ticket
      frontmatter = Frontmatter.new(@content)
      body = Body.new(@content)
      raw_fields = frontmatter.raw_fields

      Ticket.new(
        id: raw_fields["id"]? || "",
        status: Ticket.normalize_status(raw_fields["status"]? || ""),
        title: body.title,
        body: body.full_body,
        deps: Ticket.parse_array(raw_fields["deps"]?),
        links: Ticket.parse_array(raw_fields["links"]?),
        priority: raw_fields["priority"]? || "",
        assignee: raw_fields["assignee"]? || "",
        tags: Ticket.parse_array(raw_fields["tags"]?),
        parent: raw_fields["parent"]?,
        external_ref: raw_fields["external-ref"]? || "",
        type: raw_fields["type"]? || "",
        notes: Comments.new(@content).parse,
        raw_fields: raw_fields,
        created: raw_fields["created"]? || "",
        estimate: raw_fields["estimate"]?.try(&.to_i?),
        rank: raw_fields["rank"]?.try(&.to_i?),
      )
    end

    # Applies every field of `ticket` onto this document's raw text,
    # returning the updated content. Fields Frontmatter.render always
    # writes at creation time, even when blank/empty ("status", "priority",
    # "type", "deps", "links"), map to one non-overlapping, idempotent
    # raw-surgery call each and are applied unconditionally. Fields it only
    # writes when non-empty ("assignee", "tags", "parent", "external-ref")
    # go through #apply_optional instead, so an untouched, never-set field
    # doesn't gain an empty line just because some other field on the same
    # ticket changed. "id" and "created" are deliberately absent from this
    # list entirely (not even via #apply_optional) -- both are set once at
    # creation and must never be rewritten afterward, so #to_model reads
    # them but #apply never touches their raw lines.
    def apply(ticket : Ticket) : String
      content = @content
      content = Frontmatter.new(content).set("status", ticket.status)
      content = Frontmatter.new(content).set("priority", ticket.priority)
      content = apply_optional(content, "assignee", ticket.assignee)
      content = apply_optional(content, "tags", Tkx::Format.new(ticket.tags).bracket_list, blank: ticket.tags.empty?)
      content = apply_optional(content, "parent", ticket.parent || "")
      content = apply_optional(content, "external-ref", ticket.external_ref)
      content = apply_optional(content, "estimate", ticket.estimate.to_s)
      content = apply_optional(content, "rank", ticket.rank.to_s)
      content = Frontmatter.new(content).set("deps", Tkx::Format.new(ticket.deps).bracket_list)
      content = Frontmatter.new(content).set("links", Tkx::Format.new(ticket.links).bracket_list)
      content = Frontmatter.new(content).set("type", ticket.type)
      content = Body.new(content).set_title(ticket.title)
      content = Body.new(content).set_full_body(ticket.body)
      content = Comments.new(content).set_notes(ticket.notes)
      content
    end

    private def apply_optional(content : String, field : String, value : String, blank : Bool = value.empty?) : String
      return content if blank && Frontmatter.new(content).get(field).nil?
      Frontmatter.new(content).set(field, value)
    end
  end
end
