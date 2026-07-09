require "./command"

module Tkx
  module Commands
    class Edit < Command
      @[Register(name: "edit", usage: "edit <id>", summary: "Open ticket in $EDITOR")]
      def run : Int32
        return usage("edit <id>") if @args.empty?

        begin
          path = @repository.path_for(@args[0])
        rescue e : TicketNotFound | AmbiguousTicketId
          STDERR.puts e.message
          return 1
        end

        if STDIN.tty? && STDOUT.tty?
          editor = ENV["EDITOR"]?
          editor = "vi" if editor.nil? || editor.empty?
          command = editor.split(' ').reject(&.empty?)
          command << path
          Process.exec(command[0], command[1..])
        else
          puts "Edit ticket file: #{path}"
        end
        0
      end
    end
  end
end
