require "../../spec_helper"

describe "ticket show" do
  it "displays the ticket's id and title" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "show-001", "Test ticket")

      result = TkxSpec.run("show", "show-001", dir: dir)
      result.success?.should be_true
      result.stdout.should contain("id: show-001")
      result.stdout.should contain("# Test ticket")
    end
  end

  it "accepts --plain and still renders plain text (never a tty under Process.run)" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "show-001", "Test ticket")

      result = TkxSpec.run("show", "show-001", "--plain", dir: dir)
      result.success?.should be_true
      result.stdout.should contain("# Test ticket")
      result.stdout.should_not contain("\e[")
    end
  end

  it "displays every frontmatter field verbatim" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "show-001", "Full ticket")

      result = TkxSpec.run("show", "show-001", dir: dir)
      result.stdout.should contain("status: open")
      result.stdout.should contain("deps: []")
      result.stdout.should contain("links: []")
      result.stdout.should contain("type: task")
      result.stdout.should contain("priority: 2")
    end
  end

  it "shows a Blockers section for unclosed dependencies" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "show-001", "Blocked ticket")
      TkxSpec.create_ticket(dir, "show-002", "Blocker ticket")
      TkxSpec.add_dep(dir, "show-001", "show-002")

      result = TkxSpec.run("show", "show-001", dir: dir)
      result.stdout.should contain("## Blockers")
      result.stdout.should contain("show-002 [open] Blocker ticket")
    end
  end

  it "hides the Blockers section once all deps are closed" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "show-001", "Unblocked ticket")
      TkxSpec.create_ticket(dir, "show-002", "Closed blocker")
      TkxSpec.add_dep(dir, "show-001", "show-002")
      TkxSpec.set_status(dir, "show-002", "closed")

      result = TkxSpec.run("show", "show-001", dir: dir)
      result.stdout.should_not contain("## Blockers")
    end
  end

  it "shows a Blocking section for tickets this one blocks" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "show-001", "Blocker")
      TkxSpec.create_ticket(dir, "show-002", "Blocked")
      TkxSpec.add_dep(dir, "show-002", "show-001")

      result = TkxSpec.run("show", "show-001", dir: dir)
      result.stdout.should contain("## Blocking")
      result.stdout.should contain("show-002 [open] Blocked")
    end
  end

  it "excludes closed tickets from the Blocking section" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "show-001", "Blocker")
      TkxSpec.create_ticket(dir, "show-002", "Was blocked, now closed")
      TkxSpec.add_dep(dir, "show-002", "show-001")
      TkxSpec.set_status(dir, "show-002", "closed")

      result = TkxSpec.run("show", "show-001", dir: dir)
      result.stdout.should_not contain("## Blocking")
    end
  end

  it "shows a Children section for tickets whose parent is this one" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "show-001", "Parent")
      TkxSpec.create_ticket(dir, "show-002", "Child", parent: "show-001")

      result = TkxSpec.run("show", "show-001", dir: dir)
      result.stdout.should contain("## Children")
      result.stdout.should contain("show-002 [open] Child")
    end
  end

  it "shows a Linked section for symmetrically linked tickets" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "show-001", "First")
      TkxSpec.create_ticket(dir, "show-002", "Second")
      TkxSpec.link(dir, "show-001", "show-002")

      result = TkxSpec.run("show", "show-001", dir: dir)
      result.stdout.should contain("## Linked")
      result.stdout.should contain("show-002 [open] Second")
    end
  end

  it "annotates the parent field with the parent's title" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "show-001", "Parent Title")
      TkxSpec.create_ticket(dir, "show-002", "Child ticket", parent: "show-001")

      result = TkxSpec.run("show", "show-002", dir: dir)
      result.stdout.should match(/parent: show-001\s*#\s*Parent Title/)
    end
  end

  it "shows no relationship sections for a standalone ticket" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "show-001", "Loner")

      result = TkxSpec.run("show", "show-001", dir: dir)
      result.stdout.should_not contain("## Blockers")
      result.stdout.should_not contain("## Blocking")
      result.stdout.should_not contain("## Children")
      result.stdout.should_not contain("## Linked")
    end
  end

  it "shows a note's own '## ' heading line without leaking the internal escape backslash" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "show-001", "Escaped note")
      result = TkxSpec.run("add-note", "show-001", dir: dir, stdin: "Intro\n\n## Something\n\nmore text")
      result.success?.should be_true

      result = TkxSpec.run("show", "show-001", dir: dir)
      result.stdout.should contain("## Something")
      result.stdout.should_not contain("\\## Something")
    end
  end

  it "enables markdown styling on a tty unless --plain is passed" do
    TkxSpec.in_tmp_dir do |dir|
      repo = Tkx::Adapters::Filesystem::TicketRepository.new(TkxSpec.tickets_dir(dir))

      show = Tkx::Commands::Show.new(repo, ["show-001"])
      show.register_flags
      show.parser.parse!
      show.markdown_enabled?(tty: true).should be_true
      show.markdown_enabled?(tty: false).should be_false

      plain_show = Tkx::Commands::Show.new(repo, ["--plain", "show-001"])
      plain_show.register_flags
      plain_show.parser.parse!
      plain_show.markdown_enabled?(tty: true).should be_false
      plain_show.markdown_enabled?(tty: false).should be_false
    end
  end

  it "renders markdown source through the TUI engine as styled ANSI text" do
    TkxSpec.in_tmp_dir do |dir|
      repo = Tkx::Adapters::Filesystem::TicketRepository.new(TkxSpec.tickets_dir(dir))
      show = Tkx::Commands::Show.new(repo, ["show-001"])

      styled = show.styled_markdown("# Heading\n\nSome **bold** text", width: 80)
      styled.should contain("\e[")
      TUI::Term.strip_ansi(styled).should contain("Heading")
      TUI::Term.strip_ansi(styled).should contain("bold")
    end
  end

  it "fails clearly for a non-existent ticket" do
    TkxSpec.in_tmp_dir do |dir|
      Dir.mkdir_p(TkxSpec.tickets_dir(dir))

      result = TkxSpec.run("show", "nonexistent", dir: dir)
      result.success?.should be_false
      result.stderr.should contain("Error: ticket 'nonexistent' not found")
    end
  end

  it "resolves a partial id" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "show-001", "Test ticket")

      result = TkxSpec.run("show", "001", dir: dir)
      result.success?.should be_true
      result.stdout.should contain("id: show-001")
    end
  end
end
