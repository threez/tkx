require "tui"

module Tkx::Tui
  # Shared PgUp/PgDn/mouse-wheel scroll handling for Scrollable views that
  # have no click behavior of their own -- CommentsView and TicketShowView
  # both mix this in alongside TUI::Scrollable, keeping only their
  # view-specific Up/Down handling in #handle_key.
  module StandardScrollKeys
    private def handle_standard_scroll_key(ev : TUI::KeyEvent, scroll : TUI::ScrollControl) : Bool
      case ev.key
      when TUI::Key::PageUp         then scroll.up(scroll.visible); true
      when TUI::Key::PageDown       then scroll.down(scroll.visible, total: content_size); true
      when TUI::Key::MouseWheelUp   then scroll.wheel_up; true
      when TUI::Key::MouseWheelDown then scroll.wheel_down(total: content_size); true
      else                               false
      end
    end

    def handle_click(local_row : Int32, local_col : Int32, scroll : TUI::ScrollControl) : Bool
      false
    end
  end
end
