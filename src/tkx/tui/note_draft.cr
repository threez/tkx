require "../ticket"
require "../ticket_repository"

module Tkx::Tui
  # Single-field bound model for the "add note" Form::Host. Committing
  # the field (Esc out of its editor) appends the text as a note
  # immediately and resets back to blank, so re-opening the (now empty)
  # field and hitting Esc again is a harmless no-op rather than a
  # duplicate note.
  class NoteDraft
    def initialize(@repository : Tkx::TicketRepository, @ticket_id : String, @on_added : -> Nil)
      @text = ""
    end

    getter text : String

    def text=(v : String) : Nil
      @text = ""
      return if v.strip.empty?

      ticket = @repository.find!(@ticket_id)
      ticket.add_note(v)
      @repository.save(ticket)
      @on_added.call
    end
  end
end
