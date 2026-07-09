require "tui"

module Tkx::Tui
  # Small centered yes/no prompt, mirroring TUI::Popup's own
  # centered-sizing/dismiss-by-any-key shape. App intercepts every key
  # while this is on top of the NavStack (see App#handle_key) rather than
  # relying on #handle_key below -- the same convention the library
  # itself uses for Popup in its own widget_browser example -- so
  # #handle_key here only needs to satisfy Widget's abstract contract; it
  # never actually gets called.
  class ConfirmDialog < TUI::Widget
    property border_style : TUI::Style = TUI::Style.new(fg: TUI.color(:red))

    def self.centered(screen : TUI::Screen, title : String, message : String) : ConfirmDialog
      w = [message.size + 4, title.size + 4, 30].max
      w = [w, screen.cols - 4].min
      h = 5
      x = (screen.cols - w) // 2 + 1
      y = (screen.rows - h) // 2 + 1
      new(x, y, w, h, title, message)
    end

    def initialize(x : Int32, y : Int32, width : Int32, height : Int32, @title : String, @message : String)
      super(x, y, width, height)
    end

    def render : Nil
      @buffer.box(0, 0, height, width, @title, border_style)
      @buffer.set(2, 2, TUI::Term.trunc(@message, width - 4))
    end

    def handle_key(ev : TUI::KeyEvent) : Bool
      true
    end

    def status_hint : String
      "y:confirm  any other key:cancel"
    end
  end
end
