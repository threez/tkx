require "./command"

module Tkx
  module Commands
    class Notes < Command
      @[Register(name: "add-note", usage: "add-note <id> [text]", summary: "Append timestamped note (or pipe via stdin)")]
      def run : Int32
        return usage("add-note <id> [note text]") if @args.empty?

        ticket = @repository.find!(@args[0])
        rest = @args[1..]? || [] of String

        note = read_note(rest)
        return 1 unless note

        ticket.add_note(note)
        @repository.save(ticket)
        puts "Note added to #{ticket.id}"
        0
      end

      private def read_note(rest : Array(String)) : String?
        return rest.join(" ") unless rest.empty?
        return STDIN.gets_to_end.sub(/\n+\z/, "") unless STDIN.tty?

        STDERR.puts "Error: no note provided"
        nil
      end
    end
  end
end
