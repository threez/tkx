require "tui"

module Tkx::Tui
  # Shared status/priority -> color mapping, so the ticket table and the
  # ticket Show screen never drift apart on what "closed" or "P0" looks
  # like.
  class TicketStyle
    def initialize(@ticket : Tkx::Ticket)
    end

    def status_style : TUI::Style
      case @ticket.status
      when "closed"      then TUI::Style.new(fg: TUI.color(:green))
      when "in_progress" then TUI::Style.new(fg: TUI.color(:yellow))
      when "ready"       then TUI::Style.new(fg: TUI.color(:cyan))
      when "review"      then TUI::Style.new(fg: TUI.color(:magenta))
      else                    TUI::Style.new
      end
    end

    def priority_style : TUI::Style
      @ticket.priority_i <= 1 ? TUI::Style.new(fg: TUI.color(:red)) : TUI::Style.new
    end
  end
end
