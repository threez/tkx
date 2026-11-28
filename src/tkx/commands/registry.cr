require "./command"
require "./create"
require "./status"
require "./estimate"
require "./phase"
require "./rank"
require "./board"
require "./dep"
require "./link"
require "./listing"
require "./show"
require "./notes"
require "./ls"
require "./query"
require "./edit"
require "./tui"

module Tkx
  module Commands
    # Builds Commands::REGISTRY from every @[Register]-annotated method on
    # every Command subclass -- must be required after every command
    # file, so Command.subclasses sees all of them. A method carrying
    # more than one annotation (Ls#run, which answers to both "ls" and
    # "list") contributes one REGISTRY entry per annotation, in the order
    # they're written above the method. `name:` defaults to the method's
    # own name -- only needed explicitly where the CLI command name
    # differs from the method (e.g. every `run`-named method, or
    # Status#run exposing "status"). `flags:` defaults to no flags.
    {% for klass in Command.subclasses %}
      {% for method in klass.methods %}
        {% for ann in method.annotations(Register) %}
          REGISTRY[{{ ann[:name] || method.name.stringify }}] = Entry.new(
            usage: {{ ann[:usage] }},
            summary: {{ ann[:summary] }},
            run: ->(repo : Repo, rest : Array(String)) { {{ klass }}.new(repo, rest).{{ method.name }} },
            {% if ann[:flags] %}
            register_flags: ->(repo : Repo) { i = {{ klass }}.new(repo, [] of String); i.{{ ann[:flags].id }}; i.parser },
            {% end %}
          )
        {% end %}
      {% end %}
    {% end %}
  end
end
