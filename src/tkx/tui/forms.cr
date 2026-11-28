require "tui"
require "../ticket"
require "../ticket_repository"
require "../git_user"
require "./note_draft"
require "./note_edit_draft"

module Tkx::Tui
  STATUS_OPTIONS = [
    TUI::FormEnumOption.new("Backlog", "open"),
    TUI::FormEnumOption.new("Ready", "ready"),
    TUI::FormEnumOption.new("In Progress", "in_progress"),
    TUI::FormEnumOption.new("Review", "review"),
    TUI::FormEnumOption.new("Done", "closed"),
  ]

  TYPE_OPTIONS = [
    TUI::FormEnumOption.new("Bug", "bug"),
    TUI::FormEnumOption.new("Feature", "feature"),
    TUI::FormEnumOption.new("Task", "task"),
    TUI::FormEnumOption.new("Epic", "epic"),
    TUI::FormEnumOption.new("Chore", "chore"),
  ]

  # "(none)" first so an estimate can be cleared again, then the Fibonacci
  # story points tkx accepts everywhere else (Ticket::ESTIMATES).
  ESTIMATE_OPTIONS = [TUI::FormEnumOption.new("(none)", "")] +
                     Tkx::Ticket::ESTIMATES.to_a.map { |points| TUI::FormEnumOption.new(points.to_s, points.to_s) }

  PRIORITY_OPTIONS = [
    TUI::FormEnumOption.new("P0 - Critical", "0"),
    TUI::FormEnumOption.new("P1 - High", "1"),
    TUI::FormEnumOption.new("P2 - Normal", "2"),
    TUI::FormEnumOption.new("P3 - Low", "3"),
    TUI::FormEnumOption.new("P4 - Lowest", "4"),
  ]

  # Pure in-memory draft for the "New Ticket" form -- nothing is written
  # to disk until App explicitly submits it via Commands::Create.write.
  # Assignee defaults to the local git user, same as the CLI `create`
  # command, so a ticket created via either path starts assigned to
  # whoever's making it unless explicitly overridden.
  class NewTicketDraft
    property title = ""
    property description = ""
    property type = "task"
    property priority = "2"
    property assignee = Tkx::GitUser.name
    property tags = ""
    property parent = ""
  end

  # Builds form field specs from whatever tickets currently exist -- kept
  # as an instance (rather than a load-time constant) since Parent/Depends
  # On/Linked need dropdown_options built from the live ticket list, which
  # isn't known until a ticket is actually being edited.
  class FormBuilder
    def initialize(@repository : Tkx::TicketRepository)
    end

    # Every other ticket, formatted as "id: title" dropdown options for a
    # Parent/Deps/Links picker field -- `exclude_id` keeps a ticket from
    # referencing itself. Sorted by id for a stable, predictable popup order
    # (matches TicketRepository#all's own filename sort).
    def reference_options(exclude_id : String) : Array(TUI::FormEnumOption)
      @repository.all.reject { |ticket| ticket.id == exclude_id }.sort_by!(&.id)
        .map { |ticket| TUI::FormEnumOption.new("#{ticket.id}: #{ticket.title}", ticket.id) }
    end

    # Built as explicit FieldSpecs (not the TUI::Form.define macro sugar)
    # since Tkx::Ticket persists via the repository rather than an
    # auto-writing property setter -- every set: lambda here mutates the
    # ticket and immediately saves it through @repository, preserving the
    # "each field commit writes straight to the ticket file" UX the CLI's
    # own single-field commands (`tk status`, `tk create -a`, etc.) already
    # have. `tags`, `deps`, and `links` also need a String<->Array(String)
    # bridge the macro's plain `m.prop`/`m.prop = v` can't express.
    def ticket_edit_fields(target : Tkx::Ticket) : Array(TUI::Form::FieldSpec(Tkx::Ticket))
      refs = reference_options(target.id)

      [
        TUI::Form::FieldSpec(Tkx::Ticket).new(
          "Title",
          get: ->(t : Tkx::Ticket) { t.title },
          set: ->(t : Tkx::Ticket, v : String) { t.title = v; @repository.save(t); nil },
          build: -> { TUI::InputField.new.as(TUI::FormField) },
        ),
        TUI::Form::FieldSpec(Tkx::Ticket).new(
          "Created",
          get: ->(t : Tkx::Ticket) { t.created },
          # Read-only: this form library has no disabled/inert-field
          # concept, so `set` just discards whatever was typed instead of
          # persisting it -- a creation timestamp must never change.
          set: ->(_t : Tkx::Ticket, _v : String) { nil },
          build: -> { TUI::InputField.new.as(TUI::FormField) },
        ),
        TUI::Form::FieldSpec(Tkx::Ticket).new(
          "Status",
          get: ->(t : Tkx::Ticket) { t.status },
          set: ->(t : Tkx::Ticket, v : String) { t.status = v; @repository.save(t); nil },
          build: -> { TUI::EnumField.new(STATUS_OPTIONS).as(TUI::FormField) },
          rows: STATUS_OPTIONS.size,
        ),
        TUI::Form::FieldSpec(Tkx::Ticket).new(
          "Type",
          get: ->(t : Tkx::Ticket) { t.type },
          set: ->(t : Tkx::Ticket, v : String) { t.type = v; @repository.save(t); nil },
          build: -> { TUI::EnumField.new(TYPE_OPTIONS).as(TUI::FormField) },
          rows: TYPE_OPTIONS.size,
        ),
        TUI::Form::FieldSpec(Tkx::Ticket).new(
          "Priority",
          get: ->(t : Tkx::Ticket) { t.priority },
          set: ->(t : Tkx::Ticket, v : String) { t.priority = v; @repository.save(t); nil },
          build: -> { TUI::EnumField.new(PRIORITY_OPTIONS).as(TUI::FormField) },
          rows: PRIORITY_OPTIONS.size,
        ),
        TUI::Form::FieldSpec(Tkx::Ticket).new(
          "Estimate",
          get: ->(t : Tkx::Ticket) { t.estimate.to_s },
          set: ->(t : Tkx::Ticket, v : String) { t.estimate = v.to_i?; @repository.save(t); nil },
          build: -> { TUI::EnumField.new(ESTIMATE_OPTIONS).as(TUI::FormField) },
          rows: ESTIMATE_OPTIONS.size,
        ),
        TUI::Form::FieldSpec(Tkx::Ticket).new(
          "Assignee",
          get: ->(t : Tkx::Ticket) { t.assignee },
          set: ->(t : Tkx::Ticket, v : String) { t.assignee = v; @repository.save(t); nil },
          build: -> { TUI::InputField.new.as(TUI::FormField) },
        ),
        TUI::Form::FieldSpec(Tkx::Ticket).new(
          "Tags (csv)",
          get: ->(t : Tkx::Ticket) { t.tags.join(",") },
          set: ->(t : Tkx::Ticket, v : String) { t.tags = v.split(',').map(&.strip).reject(&.empty?); @repository.save(t); nil },
          build: -> { TUI::InputField.new.as(TUI::FormField) },
        ),
        TUI::Form::FieldSpec(Tkx::Ticket).new(
          "Parent",
          get: ->(t : Tkx::Ticket) { t.parent || "" },
          set: ->(t : Tkx::Ticket, v : String) { t.parent = v; @repository.save(t); nil },
          dropdown_options: [TUI::FormEnumOption.new("(none)", "")] + refs,
        ),
        TUI::Form::FieldSpec(Tkx::Ticket).new(
          "External Ref",
          get: ->(t : Tkx::Ticket) { t.external_ref },
          set: ->(t : Tkx::Ticket, v : String) { t.external_ref = v; @repository.save(t); nil },
          build: -> { TUI::InputField.new.as(TUI::FormField) },
        ),
        TUI::Form::FieldSpec(Tkx::Ticket).new(
          "Depends On",
          get: ->(t : Tkx::Ticket) { t.deps.join(",") },
          set: ->(t : Tkx::Ticket, v : String) { t.deps = v.split(',', remove_empty: true); @repository.save(t); nil },
          dropdown_options: refs,
          dropdown_multi: true,
        ),
        TUI::Form::FieldSpec(Tkx::Ticket).new(
          "Linked",
          get: ->(t : Tkx::Ticket) { t.links.join(",") },
          set: ->(t : Tkx::Ticket, v : String) { t.links = v.split(',', remove_empty: true); @repository.save(t); nil },
          dropdown_options: refs,
          dropdown_multi: true,
        ),
        TUI::Form::FieldSpec(Tkx::Ticket).new(
          "Body",
          get: ->(t : Tkx::Ticket) { t.body },
          set: ->(t : Tkx::Ticket, v : String) { t.body = v; @repository.save(t); nil },
          build: -> { TUI::ScrollableField(TUI::TextEdit).new(->(s : String) { TUI::TextEdit.new(s) }).as(TUI::FormField) },
          rows: 6,
        ),
      ] of TUI::Form::FieldSpec(Tkx::Ticket)
    end
  end

  # TUI::Form.define's macro sugar must run as a bare top-level statement
  # (it emits a helper class declaration alongside the constant
  # assignment -- see its own doc comment), so the static fields stay a
  # module-level constant here; only Parent's dropdown needs the live
  # ticket list, so #new_ticket_fields just appends it at call time.
  TUI::Form.define(NEW_TICKET_FIELDS, NewTicketDraft) do
    field :title
    field :type, options: TYPE_OPTIONS, rows: TYPE_OPTIONS.size
    field :priority, options: PRIORITY_OPTIONS, rows: PRIORITY_OPTIONS.size
    field :assignee
    field :tags, label: "Tags (csv)"
    field :description, rows: 6, edit: true
  end

  class FormBuilder
    def new_ticket_fields : Array(TUI::Form::FieldSpec(NewTicketDraft))
      refs = reference_options("")

      NEW_TICKET_FIELDS + [
        TUI::Form::FieldSpec(NewTicketDraft).new(
          "Parent",
          get: ->(m : NewTicketDraft) { m.parent },
          set: ->(m : NewTicketDraft, v : String) { m.parent = v; nil },
          dropdown_options: [TUI::FormEnumOption.new("(none)", "")] + refs,
        ),
      ]
    end
  end
end
