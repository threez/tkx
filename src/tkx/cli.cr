require "./adapters/filesystem/ticket_repository"
require "./commands/registry"
require "./commands/help"

module Tkx
  module CLI
    NO_TICKETS_DIR = {"help", "--help", "-h"}

    def self.run(argv : Array(String)) : Int32
      cmd = argv.first? || "help"
      rest = argv[1..]? || [] of String

      begin
        if NO_TICKETS_DIR.includes?(cmd)
          Commands::Help.new.run(rest)
        else
          dispatch_builtin(cmd, Env.new(cmd).init_tickets_dir, rest)
        end
      rescue e : CliError
        STDERR.puts e.message
        e.exit_code
      rescue e : TicketNotFound | AmbiguousTicketId
        STDERR.puts e.message
        1
      end
    end

    CREATE_LIKE = {"create", "tui"}

    private alias Repo = Adapters::Filesystem::TicketRepository

    private def self.dispatch_builtin(cmd : String, tickets_dir : String, rest : Array(String)) : Int32
      repo = CREATE_LIKE.includes?(cmd) ? Repo.init(tickets_dir) : Repo.new(tickets_dir)

      if entry = Commands::REGISTRY[cmd]?
        entry.run.call(repo, rest)
      else
        STDERR.puts "Unknown command: #{cmd}"
        Commands::Help.new(STDERR).run
        1
      end
    end
  end
end
