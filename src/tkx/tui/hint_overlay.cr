require "tui"

module Tkx::Tui
  # Wraps any top-level Widget to append extra status-bar hint text for
  # App-level global key bindings (e.g. "n:new  d:delete") that the
  # wrapped widget itself has no idea about. Runtime reads a page's
  # #status_hint directly off whatever's on top of the NavStack, so this
  # is the only hook available for layering app-global hints on top of a
  # library widget's own hint text without subclassing it.
  class HintOverlay < TUI::Widget
    def initialize(@inner : TUI::Widget, @extra_hint : -> String)
      super(@inner.x, @inner.y, @inner.width, @inner.height)
    end

    # Delegates entirely to #inner rather than drawing into our own
    # buffer -- #inner is the thing that actually needs to see this
    # frame's real x/y/width/height (kept in sync here since Runtime
    # resizes only the outermost widget on push/pop/resize).
    def composite(screen : TUI::Screen) : Nil
      @inner.x = x
      @inner.y = y
      @inner.width = width
      @inner.height = height
      @inner.composite(screen)
    end

    def render : Nil
    end

    def handle_key(ev : TUI::KeyEvent) : Bool
      @inner.handle_key(ev)
    end

    def status_hint : String
      "#{@inner.status_hint}  #{@extra_hint.call}"
    end
  end
end
