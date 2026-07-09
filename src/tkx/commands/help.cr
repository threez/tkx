require "../adapters/filesystem/ticket_repository"
require "./registry"

module Tkx
  module Commands
    class Help
      def initialize(@io : IO = STDOUT)
      end

      def run(args : Array(String) = [] of String) : Int32
        name = args.first?
        return command_help(name) if name

        general_help
        0
      end

      private def general_help : Nil
        name = Tkx.program_name

        lines = [
          "#{name} - minimal ticket system with dependency tracking",
          "",
          "Usage: #{name} <command> [args]",
          "",
          "Commands:",
        ]
        REGISTRY.each do |cmd, entry|
          lines << "  %-10s %s" % [cmd, entry.summary]
        end

        lines << ""
        lines << "Run '#{name} help <command>' for details on a specific command."
        lines << ""
        lines << "Tickets stored as markdown files in .tickets/"
        lines << "Supports partial ID matching (e.g., '#{name} show 5c4' matches 'nw-5c46')"

        @io.puts lines.join("\n")
      end

      # `register_flags` builds its throwaway instance/parser via a
      # placeholder repository path -- safe because constructing a
      # filesystem TicketRepository does no I/O, and #register_flags never
      # calls ArgParser#parse!, so nothing that closure captured ever runs.
      private def command_help(name : String) : Int32
        entry = REGISTRY[name]?
        unless entry
          STDERR.puts "Unknown command: #{name}"
          general_help
          return 1
        end

        lines = ["Usage: #{Tkx.program_name} #{entry.usage}", "", "  #{entry.summary}"]

        if register = entry.register_flags
          docs = register.call(Adapters::Filesystem::TicketRepository.new("")).docs
          unless docs.empty?
            lines << ""
            docs.each { |names, desc| lines << "  %-24s %s" % [names, desc] }
          end
        end

        @io.puts lines.join("\n")
        0
      end
    end
  end
end
