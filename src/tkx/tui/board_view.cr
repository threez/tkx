require "tui"
require "../board"
require "../ticket_repository"
require "./ticket_style"

module Tkx::Tui
  # Full-screen kanban board: one bordered column per lifecycle phase (see
  # Tkx::Ticket::PHASES), cards ordered by Ticket#sort_key. Every change
  # (moving a card to another phase, reordering, re-estimating) is saved
  # through the repository immediately, then the board reloads from disk --
  # the same save-on-change convention the edit forms use.
  class BoardView < TUI::Widget
    SELECTED_BORDER = TUI::Style.new(fg: TUI.color(:yellow))
    MUTED_BORDER    = TUI::Style.new(fg: TUI.color(:gray))
    CURSOR          = TUI::Style.new(reverse: true)

    # Fires with the highlighted ticket on Enter.
    property on_activate : Proc(Tkx::Ticket, Nil)?

    def self.full_screen(screen : TUI::Screen, repository : Tkx::TicketRepository) : BoardView
      new(repository, 1, 1, screen.cols, screen.rows - 1)
    end

    def initialize(@repository : Tkx::TicketRepository, x : Int32, y : Int32, width : Int32, height : Int32)
      super(x, y, width, height)
      @board = Tkx::Board.new(@repository.all)
      @rows = Array(Int32).new(@board.columns.size, 0)
      @message = ""
      # Open on the first phase that has cards, so a cursor is visible
      # right away even when the backlog is empty.
      @col = @board.columns.index { |column| !column.tickets.empty? } || 0
    end

    # Re-reads every ticket from disk. The cursor stays on the same ticket
    # if it still exists (even if it moved phase or position, e.g. changed
    # from the CLI), otherwise it stays at its old position, clamped.
    def reload : Nil
      id = current_ticket.try(&.id)
      reload_and_select(id)
    end

    def current_ticket : Tkx::Ticket?
      @board.columns[@col].tickets[@rows[@col]]?
    end

    def render : Nil
      columns = @board.columns
      base = width // columns.size

      columns.each_with_index do |column, col_index|
        left = col_index * base
        col_width = col_index == columns.size - 1 ? width - left : base
        selected = col_index == @col
        @buffer.box(0, left, height, col_width, column.header, selected ? SELECTED_BORDER : MUTED_BORDER)
        render_cards(column, col_index, left, col_width, selected)
      end
    end

    def handle_key(ev : TUI::KeyEvent) : Bool
      @message = ""

      case ev.key
      when TUI::Key::Left  then move_column(-1)
      when TUI::Key::Right then move_column(1)
      when TUI::Key::Up    then move_row(-1)
      when TUI::Key::Down  then move_row(1)
      when TUI::Key::Enter then activate
      when TUI::Key::Char  then handle_char(ev.char)
      else                      false
      end
    end

    def status_hint : String
      hint = " h/l:column  j/k:card  H/L:move phase  K/J:reorder  +/-:estimate  Enter:open  r:reload  Esc:back"
      @message.empty? ? hint : " #{@message}  |#{hint}"
    end

    private def handle_char(char : Char) : Bool
      case char
      when 'h' then move_column(-1)
      when 'l' then move_column(1)
      when 'k' then move_row(-1)
      when 'j' then move_row(1)
      when 'H' then move_phase(-1)
      when 'L' then move_phase(1)
      when 'K' then reorder("up")
      when 'J' then reorder("down")
      when '+' then change_estimate(1)
      when '-' then change_estimate(-1)
      else          false
      end
    end

    private def render_cards(column : Tkx::Board::Column, col_index : Int32, left : Int32, col_width : Int32, selected : Bool) : Nil
      inner = col_width - 2
      visible = height - 2
      return if inner < 1 || visible < 1

      offset = Math.max(@rows[col_index] - visible + 1, 0)
      column.tickets.each_with_index do |ticket, i|
        next if i < offset
        row = i - offset
        break if row >= visible

        text = fit(Tkx::Board.card(ticket), inner)
        style = selected && i == @rows[col_index] ? CURSOR : TicketStyle.new(ticket).priority_style
        @buffer.set(1 + row, left + 1, TUI::Term.apply(style, text))
      end
    end

    private def fit(text : String, width : Int32) : String
      text = text[0, width - 1] + "…" if text.size > width
      text.ljust(width)
    end

    private def move_column(delta : Int32) : Bool
      @col = (@col + delta).clamp(0, @board.columns.size - 1)
      clamp_cursor
      true
    end

    private def move_row(delta : Int32) : Bool
      last = Math.max(@board.columns[@col].tickets.size - 1, 0)
      @rows[@col] = (@rows[@col] + delta).clamp(0, last)
      true
    end

    private def activate : Bool
      if ticket = current_ticket
        @on_activate.try &.call(ticket)
      end
      true
    end

    # H/L: move the card one phase left/right. Moving into "ready" needs an
    # estimate, same rule as `tkx phase`. The card lands at the bottom of
    # its new phase (rank cleared) rather than inheriting a stale position.
    private def move_phase(delta : Int32) : Bool
      ticket = current_ticket
      target = @col + delta
      return true unless ticket && target >= 0 && target < @board.columns.size

      status = @board.columns[target].status
      if status == "ready" && ticket.estimate.nil?
        @message = "#{ticket.id} needs an estimate before it can be ready (press +)"
        return true
      end

      ticket.status = status
      ticket.rank = nil
      @repository.save(ticket)
      reload_and_select(ticket.id)
      true
    end

    private def reorder(move : String) : Bool
      if ticket = current_ticket
        Tkx::Board.reorder(@repository, ticket, move)
        reload_and_select(ticket.id)
      end
      true
    end

    # +/-: step the estimate through Ticket::ESTIMATES; stepping below the
    # smallest value clears it.
    private def change_estimate(delta : Int32) : Bool
      ticket = current_ticket
      return true unless ticket

      values = Tkx::Ticket::ESTIMATES.to_a
      index = ticket.estimate.try { |points| values.index(points) } || -1
      index = (index + delta).clamp(-1, values.size - 1)
      ticket.estimate = index < 0 ? nil : values[index]
      @repository.save(ticket)
      reload_and_select(ticket.id)
      true
    end

    private def reload_and_select(id : String?) : Nil
      @board = Tkx::Board.new(@repository.all)
      if id
        @board.columns.each_with_index do |column, col_index|
          if row = column.tickets.index { |ticket| ticket.id == id }
            @col = col_index
            @rows[col_index] = row
          end
        end
      end
      clamp_cursor
    end

    private def clamp_cursor : Nil
      @board.columns.each_with_index do |column, col_index|
        @rows[col_index] = @rows[col_index].clamp(0, Math.max(column.tickets.size - 1, 0))
      end
    end
  end
end
