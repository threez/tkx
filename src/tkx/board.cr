require "./ticket"
require "./ticket_repository"

module Tkx
  # Groups tickets into one column per lifecycle phase (see Ticket::PHASES),
  # each ordered by Ticket#sort_key. Pure data -- shared by the `board`
  # command and the TUI board view, so both always agree.
  class Board
    class Column
      getter status : String
      getter label : String
      getter tickets : Array(Ticket)

      def initialize(@status : String, @label : String, @tickets : Array(Ticket))
      end

      # Sum of story points in this column (unestimated tickets count 0).
      def points : Int32
        tickets.sum { |ticket| ticket.estimate || 0 }
      end

      def unestimated : Int32
        tickets.count { |ticket| ticket.estimate.nil? }
      end

      def header : String
        "#{label.upcase} (#{tickets.size} · #{points} pts)"
      end
    end

    getter columns : Array(Column)

    def initialize(tickets : Array(Ticket))
      @columns = Ticket::PHASES.to_a.map do |(status, label)|
        column = tickets.select { |ticket| ticket.status == status }.sort_by!(&.sort_key)
        Column.new(status, label, column)
      end
    end

    def column(status : String) : Column?
      columns.find { |col| col.status == status }
    end

    REORDER_MOVES = {"top", "up", "down", "bottom"}

    # Zero-based target index for a reorder `move` (top|up|down|bottom or a
    # 1-based position), or nil when `move` is not understood.
    def self.target_index(move : String, from : Int32, size : Int32) : Int32?
      case move
      when "top"    then 0
      when "bottom" then size - 1
      when "up"     then Math.max(from - 1, 0)
      when "down"   then Math.min(from + 1, size - 1)
      else
        position = move.to_i?
        position && position >= 1 && position <= size ? position - 1 : nil
      end
    end

    # Moves `ticket` within its current phase and renumbers that phase's
    # ranks 1..n, saving only tickets whose rank actually changed so
    # untouched files stay untouched. Returns {new 1-based position, column
    # size}, or nil when `move` is not understood.
    def self.reorder(repository : TicketRepository, ticket : Ticket, move : String) : {Int32, Int32}?
      column = repository.all.select { |other| other.status == ticket.status }.sort_by!(&.sort_key)
      from = column.index { |other| other.id == ticket.id } || 0
      to = target_index(move, from, column.size)
      return unless to

      column.insert(to, column.delete_at(from))
      column.each_with_index do |other, i|
        next if other.rank == i + 1
        other.rank = i + 1
        repository.save(other)
      end
      {to + 1, column.size}
    end

    # One card line: "id [5] title" ("[-]" when unestimated).
    def self.card(ticket : Ticket) : String
      points = ticket.estimate ? ticket.estimate.to_s : "-"
      "#{ticket.id} [#{points}] #{ticket.title}"
    end

    # Plain-text rendering. Side-by-side columns when `width` allows at
    # least MIN_COLUMN_WIDTH per column, stacked sections otherwise.
    MIN_COLUMN_WIDTH = 22

    def render(width : Int32 = 120) : String
      col_width = (width - (columns.size - 1) * 3) // columns.size
      col_width >= MIN_COLUMN_WIDTH ? render_columns(col_width) : render_stacked
    end

    private def render_stacked : String
      String.build do |io|
        columns.each_with_index do |col, i|
          io << '\n' unless i == 0
          io << col.header << '\n'
          col.tickets.each { |ticket| io << "  " << Board.card(ticket) << '\n' }
        end
      end
    end

    private def render_columns(col_width : Int32) : String
      rows = columns.max_of?(&.tickets.size) || 0
      String.build do |io|
        io << columns.map { |col| fit(col.header, col_width) }.join(" | ") << '\n'
        io << columns.map { "-" * col_width }.join("-+-") << '\n'
        rows.times do |row|
          cells = columns.map do |col|
            ticket = col.tickets[row]?
            fit(ticket ? Board.card(ticket) : "", col_width)
          end
          io << cells.join(" | ").rstrip << '\n'
        end
      end
    end

    private def fit(text : String, width : Int32) : String
      text = text[0, width - 1] + "…" if text.size > width
      text.ljust(width)
    end
  end
end
