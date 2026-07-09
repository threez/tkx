require "../ticket_repository"

module Tkx
  module Commands
    alias Repo = Tkx::TicketRepository

    # Declares a CLI-visible command backed by the annotated instance
    # method (CLI dispatch calls that exact method) -- put it directly
    # above the `def` it describes, e.g. Status's `start`/`close`/
    # `reopen`/`run`. Stack more than one on the same def when two command
    # names share an implementation (see Ls's `run`, which answers to
    # both "ls" and "list"). `name:` defaults to the method's own name --
    # give it explicitly only where the CLI name differs (every
    # `run`-named method, Status#run's "status", Dep#run's "dep"). `flags:`
    # names the `register_*` method (see Command#register_flags) whose
    # registrations `tkx help <cmd>` should document; omit it when the
    # command takes none. Every argument must be a compile-time literal
    # (annotations can't hold interpolated strings or constant references
    # resolved from the annotated method's own scope), so a summary that
    # would otherwise interpolate a constant is written out by hand
    # instead -- see Status::VALID_STATUSES's usage.
    #
    # Commands::REGISTRY is assembled from these annotations by
    # Commands::Registry (registry.cr), once every command class has been
    # required.
    annotation Register
    end

    # Shared flag-parsing DSL every command builds its own argument
    # handling on top of (via Command#parser, or directly for a sub-slice
    # of args like Dep#tree's) -- one implementation, one set of accepted
    # syntaxes and error messages, instead of each command re-deriving its
    # own loop. Every flag/switch can carry an optional `desc:` -- the same
    # registration call that wires up real parsing also feeds #docs, which
    # is what `tkx help <cmd>` renders (see Command.register), so a
    # flag's behavior and its documentation can never drift apart.
    class ArgParser
      record FlagSpec, names : Array(String), takes_value : Bool, desc : String?, handler : Proc(String, Nil)

      def initialize(@args : Array(String))
        @flags = {} of String => FlagSpec
        @order = [] of FlagSpec
        @positional = nil.as(Proc(String, Nil)?)
      end

      # Registers a value-taking flag under one or more aliases. Accepts
      # both space ("--foo bar") and, for any "--"-prefixed alias, equals
      # ("--foo=bar") syntax.
      def flag(*names : String, desc : String? = nil, &block : String -> Nil) : self
        register(names.to_a, true, desc, block)
      end

      # Boolean/no-value flag (e.g. dep tree's --full).
      def switch(*names : String, desc : String? = nil, &block : -> Nil) : self
        register(names.to_a, false, desc, ->(_v : String) { block.call; nil })
      end

      # Called once per non-flag argument, in order. Commands that want
      # "last one wins" (create's title) just overwrite in their own
      # block; commands that want variadic collection push into their own
      # array from within it.
      def positional(&block : String -> Nil) : self
        @positional = block
        self
      end

      # Walks @args, dispatching to the registered handlers. Returns false
      # (after printing to STDERR) on the first value-flag missing its
      # value, or the first unrecognized "-"-prefixed argument.
      def parse! : Bool
        i = 0
        while i < @args.size
          arg = @args[i]

          if spec = @flags[arg]?
            unless spec.takes_value
              spec.handler.call("")
              i += 1
              next
            end

            value = @args[i + 1]?
            unless value
              STDERR.puts "Error: option '#{arg}' requires a value"
              return false
            end
            spec.handler.call(value)
            i += 2
          elsif eq = matching_equals_flag(arg)
            name, value = eq
            @flags[name].handler.call(value)
            i += 1
          elsif arg.starts_with?('-')
            STDERR.puts "Unknown option: #{arg}"
            return false
          else
            @positional.try &.call(arg)
            i += 1
          end
        end
        true
      end

      # `{"-d, --description", "Description text"}` per registered
      # flag/switch, in registration order -- the source `tkx help <cmd>`
      # renders its flags list from.
      def docs : Array({String, String})
        @order.map { |spec| {spec.names.join(", "), spec.desc || ""} }
      end

      private def register(names : Array(String), takes_value : Bool, desc : String?, handler : Proc(String, Nil)) : self
        spec = FlagSpec.new(names, takes_value, desc, handler)
        names.each { |name| @flags[name] = spec }
        @order << spec
        self
      end

      private def matching_equals_flag(arg : String) : {String, String}?
        return nil unless arg.starts_with?("--") && arg.includes?('=')

        name, value = arg.split('=', 2)
        @flags[name]? ? {name, value} : nil
      end
    end

    # One entry per CLI-visible command name -- some Command subclasses
    # expose more than one (Status/Listing/Dep/Link), so this is keyed by
    # name, not by class. `run` is what CLI.dispatch_builtin actually
    # calls. `register_flags`, where present, builds a throwaway instance
    # bound to empty args and calls the exact same flag-registration
    # method real parsing uses, then hands back that instance's populated
    # ArgParser -- so `tkx help <cmd>` lists exactly the flags that
    # command actually accepts, from one declaration, not a separately
    # hand-maintained description that could drift out of sync. Safe to
    # call for any command: constructing a Command subclass never touches
    # the repository or filesystem by itself, and #register_flags only
    # wires up closures -- it never calls ArgParser#parse!, so none of
    # those closures ever fire.
    record Entry,
      usage : String,
      summary : String,
      run : Proc(Repo, Array(String), Int32),
      register_flags : Proc(Repo, ArgParser)? = nil

    REGISTRY = {} of String => Entry

    # Shared parent for every command dispatched by CLI::DISPATCH -- all of
    # them take (repository, args), except Help (a static usage-text
    # printer with no repository/args at all, deliberately not a
    # subclass). Standardizes the "bad usage"/"bad value" messages that
    # every command used to hand-roll separately, and gives access to
    # ArgParser for the ones that have flags to parse.
    abstract class Command
      # Bound to the full @args -- commands that parse a sub-slice instead
      # (e.g. Dep#tree, which only sees @args[1..]) build their own local
      # ArgParser rather than using this one.
      getter parser : ArgParser

      def initialize(@repository : Tkx::TicketRepository, @args : Array(String))
        @parser = ArgParser.new(@args)
      end

      protected def usage(usage_line : String) : Int32
        STDERR.puts "Usage: #{Tkx.program_name} #{usage_line}"
        1
      end

      protected def error(message : String) : Int32
        STDERR.puts message
        1
      end

      # Generalizes Status's own "is this one of the valid statuses"
      # check so any command validating an enum-like value gets the same
      # message shape.
      protected def validate_one_of(value : String, allowed : Enumerable(String), label : String) : Bool
        return true if allowed.includes?(value)

        error("Error: invalid #{label} '#{value}'. Must be one of: #{allowed.join(" ")}")
        false
      end

      # Overridden by commands that take flags, to register them on
      # #parser without doing any actual work -- see Create#register_flags
      # for the shape. Commands::Registry calls this (via a throwaway
      # instance bound to empty args, never a real repository read/write)
      # to build `tkx help <cmd>`'s flags list from the exact same
      # registration real parsing uses. Default no-op for commands with no
      # flags to document.
      def register_flags : Nil
      end
    end
  end
end
