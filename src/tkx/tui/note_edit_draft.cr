require "../ticket"
require "../ticket_repository"

module Tkx::Tui
  # Single-field bound model for the "edit note" Form::Host -- distinct
  # from NoteDraft (which always appends a new note): this rewrites the
  # note at `index` in place, keeping its original timestamp. `index` is
  # only ever resolved and used within one synchronous edit session (open
  # form -> commit -> close), so it stays valid even though nothing
  # re-checks it against concurrent changes -- nothing else can mutate
  # the file while this TUI is running.
  class NoteEditDraft
    def initialize(@repository : Tkx::TicketRepository, @ticket_id : String, @index : Int32, initial_text : String, @on_saved : -> Nil)
      @text = initial_text
    end

    getter text : String

    def text=(v : String) : Nil
      return if v == @text

      ticket = @repository.find!(@ticket_id)
      notes = ticket.notes
      note = notes[@index]?
      return unless note

      notes[@index] = Tkx::Ticket::Note.new(note.timestamp, v)
      ticket.notes = notes
      @repository.save(ticket)
      @text = v
      @on_saved.call
    end
  end
end
