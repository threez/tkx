require "tui"
require "./command"

module Tkx
  module Commands
    class Show < Command
      def initialize(repository : Tkx::TicketRepository, args : Array(String))
        super(repository, args)
        @plain = false
        @id = ""
      end

      @[Register(name: "show", usage: "show <id> [options]", summary: "Display ticket", flags: :register_flags)]
      def run : Int32
        register_flags
        return 1 unless parser.parse!
        return usage("show <id> [options]") if @id.empty?

        target = @repository.find!(@id)
        by_id = @repository.index

        output = render(target, by_id)

        pager = non_empty_env("TICKET_PAGER") || non_empty_env("PAGER")
        if STDOUT.tty? && pager
          run_through_pager(pager, output)
        else
          puts output
        end
        0
      end

      def register_flags : Nil
        parser.switch("--plain", desc: "Disable markdown styling even in an interactive terminal") { @plain = true }
        parser.positional { |v| @id = v }
      end

      # `tty:` defaults to the real check but is overridable so specs can
      # drive both branches deterministically without needing an actual
      # pty (Process.run-based specs never get one).
      def markdown_enabled?(tty : Bool = STDOUT.tty?) : Bool
        tty && !@plain
      end

      # The same Markdown-to-ANSI pipeline TUI::MarkdownView and
      # Tkx::Tui::TicketShowView use (see ticket_show_view.cr) -- a pure
      # batch function, so it's just as usable here as inside the
      # interactive TUI.
      def styled_markdown(source : String, width : Int32 = TUI::Term.size[:cols]) : String
        blocks = TUI::Markdown::Parser.parse(source)
        layout = TUI::Markdown::Layout.layout(blocks, width)
        layout.map { |row| row.join { |run| TUI::Term.apply(run.style, run.text) } }.join("\n")
      end

      private def non_empty_env(name : String) : String?
        v = ENV[name]?
        v && !v.empty? ? v : nil
      end

      private def render(target : Ticket, by_id : Hash(String, Ticket)) : String
        frontmatter = frontmatter_lines(target, by_id)
        document = document_lines(target, by_id).join("\n")

        body = markdown_enabled? ? styled_markdown(document) : document
        (frontmatter + [body]).join("\n")
      end

      private def document_lines(target : Ticket, by_id : Hash(String, Ticket)) : Array(String)
        lines = ["# #{target.title}", ""]
        unless target.body.empty?
          lines.concat(target.body.split('\n'))
          lines << ""
        end
        lines.concat(notes_lines(target.notes))

        blockers = target.deps.select { |dep_id| by_id[dep_id]?.try(&.status) != "closed" }
        append_section(lines, "Blockers", blockers) { |dep_id| by_id[dep_id]? }

        blocking = by_id.values.select { |ticket| ticket.status != "closed" && ticket.deps.includes?(target.id) }.sort_by!(&.id)
        append_section(lines, "Blocking", blocking.map(&.id)) { |id| by_id[id]? }

        children = by_id.values.select { |ticket| ticket.parent == target.id }.sort_by!(&.id)
        append_section(lines, "Children", children.map(&.id)) { |id| by_id[id]? }

        append_section(lines, "Linked", target.links) { |id| by_id[id]? }

        lines
      end

      # Emits the frontmatter block verbatim (it's never touched by the
      # notes-body escaping below, so a raw slice of the file is safe here),
      # except the "parent:" line (if any) gets the parent's title appended
      # as a trailing comment.
      private def frontmatter_lines(target : Ticket, by_id : Hash(String, Ticket)) : Array(String)
        raw_lines = @repository.raw_content(target.id).split('\n')
        open_idx = raw_lines.index("---")
        return [] of String unless open_idx

        close_idx = raw_lines[(open_idx + 1)..].index("---")
        return [] of String unless close_idx
        close_idx += open_idx + 1

        raw_lines[open_idx..close_idx].map do |line|
          next line unless line.starts_with?("parent:")
          parent_id = line[("parent:".size)..].lstrip(' ')
          title = by_id[parent_id]?.try(&.title)
          title ? "#{line}  # #{title}" : line
        end
      end

      # Rebuilt from the already-parsed, already-unescaped Ticket::Note
      # values (see Comments#parse/#escape_heading_lookalike) rather than a
      # raw slice of the file -- a note whose text starts a line with "## "
      # is stored on disk with a backslash escape so it can't be mistaken
      # for the "## Notes" section boundary; showing that raw would leak the
      # backslash into what's meant to read as the user's own text.
      private def notes_lines(notes : Array(Ticket::Note)) : Array(String)
        return [] of String if notes.empty?

        lines = ["## Notes", ""]
        notes.each_with_index do |note, i|
          lines << "**#{note.timestamp}**"
          lines << ""
          lines.concat(note.body.split('\n'))
          lines << "" unless i == notes.size - 1
        end
        lines
      end

      private def append_section(lines : Array(String), header : String, ids : Array(String), & : String -> Ticket?) : Nil
        return if ids.empty?

        lines << ""
        lines << "## #{header}"
        lines << ""
        ids.each do |id|
          t = yield id
          lines << "- #{id} [#{t.try(&.status)}] #{t.try(&.title)}"
        end
      end

      private def run_through_pager(pager_cmd : String, content : String) : Nil
        parts = pager_cmd.split(' ').reject(&.empty?)
        return puts(content) if parts.empty?

        Process.run(parts[0], parts[1..],
          input: Process::Redirect::Pipe,
          output: Process::Redirect::Inherit,
          error: Process::Redirect::Inherit) do |proc|
          proc.input.puts content
          proc.input.close
        end
      end
    end
  end
end
