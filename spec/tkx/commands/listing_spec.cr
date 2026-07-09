require "../../spec_helper"

describe "ticket ls/list" do
  it "lists all tickets" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "list-0001", "First ticket")
      TkxSpec.create_ticket(dir, "list-0002", "Second ticket")
      result = TkxSpec.run("ls", dir: dir)
      result.success?.should be_true
      result.stdout.should contain("list-0001")
      result.stdout.should contain("list-0002")
    end
  end

  it "the list alias behaves identically to ls" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "list-0001", "First ticket")
      result = TkxSpec.run("list", dir: dir)
      result.success?.should be_true
      result.stdout.should contain("list-0001")
    end
  end

  it "formats each line as <id> [<status>] - <title>" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "list-0001", "My ticket")
      result = TkxSpec.run("ls", dir: dir)
      result.stdout.should match(/list-0001\s+\[open\]\s+-\s+My ticket/)
    end
  end

  it "filters by --status=" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "list-0001", "Open ticket")
      TkxSpec.create_ticket(dir, "list-0002", "Closed ticket")
      TkxSpec.set_status(dir, "list-0002", "closed")
      result = TkxSpec.run("ls", "--status=open", dir: dir)
      result.stdout.should contain("list-0001")
      result.stdout.should_not contain("list-0002")
    end
  end

  it "rejects an unknown flag" do
    TkxSpec.in_tmp_dir do |dir|
      Dir.mkdir_p(TkxSpec.tickets_dir(dir))
      result = TkxSpec.run("ls", "--bogus-flag", dir: dir)
      result.success?.should be_false
      result.stderr.should contain("Unknown option: --bogus-flag")
    end
  end

  it "shows a dependency suffix for tickets with deps" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "list-0001", "Main ticket")
      TkxSpec.create_ticket(dir, "list-0002", "Dep ticket")
      TkxSpec.add_dep(dir, "list-0001", "list-0002")
      result = TkxSpec.run("ls", dir: dir)
      result.stdout.should contain("<- [list-0002]")
    end
  end

  it "prints nothing when there are no tickets" do
    TkxSpec.in_tmp_dir do |dir|
      Dir.mkdir_p(TkxSpec.tickets_dir(dir))
      result = TkxSpec.run("ls", dir: dir)
      result.stdout.should eq("")
    end
  end
end

describe "ticket open" do
  it "lists only open tickets" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "open-0001", "Open ticket")
      TkxSpec.create_ticket(dir, "open-0002", "In progress ticket")
      TkxSpec.set_status(dir, "open-0002", "in_progress")
      TkxSpec.create_ticket(dir, "open-0003", "Closed ticket")
      TkxSpec.set_status(dir, "open-0003", "closed")

      result = TkxSpec.run("open", dir: dir)
      result.success?.should be_true
      result.stdout.should contain("open-0001")
      result.stdout.should_not contain("open-0002")
      result.stdout.should_not contain("open-0003")
    end
  end
end

describe "ticket active" do
  it "lists open and in_progress tickets, excluding closed" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "active-0001", "Open ticket")
      TkxSpec.create_ticket(dir, "active-0002", "In progress ticket")
      TkxSpec.set_status(dir, "active-0002", "in_progress")
      TkxSpec.create_ticket(dir, "active-0003", "Closed ticket")
      TkxSpec.set_status(dir, "active-0003", "closed")

      result = TkxSpec.run("active", dir: dir)
      result.success?.should be_true
      result.stdout.should contain("active-0001")
      result.stdout.should contain("active-0002")
      result.stdout.should_not contain("active-0003")
    end
  end
end

describe "ticket mine" do
  it "fails clearly when git has no configured user.name" do
    TkxSpec.in_tmp_dir do |dir|
      Dir.mkdir_p(TkxSpec.tickets_dir(dir))
      result = TkxSpec.run("mine", dir: dir, env: {"HOME" => dir})
      result.success?.should be_false
      result.stderr.should contain("Error: no git user.name configured")
    end
  end

  it "lists every status by default when git user.name is configured" do
    TkxSpec.in_tmp_dir do |dir|
      Process.run("git", ["init", "-q"], chdir: dir)
      Process.run("git", ["config", "user.name", "Repo Local Name"], chdir: dir)

      TkxSpec.create_ticket(dir, "mine-0001", "Mine, open")
      TkxSpec.set_assignee(dir, "mine-0001", "Repo Local Name")
      TkxSpec.create_ticket(dir, "mine-0002", "Mine, closed")
      TkxSpec.set_assignee(dir, "mine-0002", "Repo Local Name")
      TkxSpec.set_status(dir, "mine-0002", "closed")
      TkxSpec.create_ticket(dir, "mine-0003", "Not mine")
      TkxSpec.set_assignee(dir, "mine-0003", "Someone Else")

      result = TkxSpec.run("mine", dir: dir, env: {"HOME" => dir})
      result.success?.should be_true
      result.stdout.should contain("mine-0001")
      result.stdout.should contain("mine-0002")
      result.stdout.should_not contain("mine-0003")
    end
  end

  it "narrows to open/in_progress/active via flags" do
    TkxSpec.in_tmp_dir do |dir|
      Process.run("git", ["init", "-q"], chdir: dir)
      Process.run("git", ["config", "user.name", "Repo Local Name"], chdir: dir)

      TkxSpec.create_ticket(dir, "mine-0001", "Mine, open")
      TkxSpec.set_assignee(dir, "mine-0001", "Repo Local Name")
      TkxSpec.create_ticket(dir, "mine-0002", "Mine, in progress")
      TkxSpec.set_assignee(dir, "mine-0002", "Repo Local Name")
      TkxSpec.set_status(dir, "mine-0002", "in_progress")
      TkxSpec.create_ticket(dir, "mine-0003", "Mine, closed")
      TkxSpec.set_assignee(dir, "mine-0003", "Repo Local Name")
      TkxSpec.set_status(dir, "mine-0003", "closed")

      open_result = TkxSpec.run("mine", "--open", dir: dir, env: {"HOME" => dir})
      open_result.stdout.should contain("mine-0001")
      open_result.stdout.should_not contain("mine-0002")
      open_result.stdout.should_not contain("mine-0003")

      in_progress_result = TkxSpec.run("mine", "--in_progress", dir: dir, env: {"HOME" => dir})
      in_progress_result.stdout.should contain("mine-0002")
      in_progress_result.stdout.should_not contain("mine-0001")

      active_result = TkxSpec.run("mine", "--active", dir: dir, env: {"HOME" => dir})
      active_result.stdout.should contain("mine-0001")
      active_result.stdout.should contain("mine-0002")
      active_result.stdout.should_not contain("mine-0003")
    end
  end
end

describe "ticket ready" do
  it "includes a ticket with no deps" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "ready-001", "Ready ticket")
      result = TkxSpec.run("ready", dir: dir)
      result.success?.should be_true
      result.stdout.should contain("ready-001")
    end
  end

  it "includes a ticket whose only dep is already closed" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "ready-001", "Main ticket")
      TkxSpec.create_ticket(dir, "ready-002", "Closed dependency")
      TkxSpec.add_dep(dir, "ready-001", "ready-002")
      TkxSpec.set_status(dir, "ready-002", "closed")
      result = TkxSpec.run("ready", dir: dir)
      result.stdout.should contain("ready-001")
    end
  end

  it "excludes a ticket with an unclosed dep" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "ready-001", "Blocked ticket")
      TkxSpec.create_ticket(dir, "ready-002", "Open dependency")
      TkxSpec.add_dep(dir, "ready-001", "ready-002")
      result = TkxSpec.run("ready", dir: dir)
      result.stdout.should_not contain("ready-001")
      result.stdout.should contain("ready-002")
    end
  end

  it "excludes closed tickets even without deps" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "ready-001", "Closed ticket")
      TkxSpec.set_status(dir, "ready-001", "closed")
      result = TkxSpec.run("ready", dir: dir)
      result.stdout.should_not contain("ready-001")
    end
  end

  it "formats each line as <id> [P<priority>][<status>] - <title>" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "ready-001", "Priority ticket")
      result = TkxSpec.run("ready", dir: dir)
      result.stdout.should match(/ready-001\s+\[P2\]\[open\]\s+-\s+Priority ticket/)
    end
  end

  it "sorts by priority ascending, then id ascending as a tiebreak" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "ready-003", "Low priority", priority: 3)
      TkxSpec.create_ticket(dir, "ready-001", "High priority A", priority: 1)
      TkxSpec.create_ticket(dir, "ready-002", "High priority B", priority: 1)
      result = TkxSpec.run("ready", dir: dir)
      lines = result.stdout.split("\n").reject(&.empty?)
      lines.size.should eq(3)
      lines[0].should contain("ready-001")
      lines[1].should contain("ready-002")
      lines[2].should contain("ready-003")
    end
  end

  it "filters by -a assignee" do
    TkxSpec.in_tmp_dir do |dir|
      alice = TkxSpec.run("create", "Alice's ticket", "-a", "Alice", dir: dir).stdout
      TkxSpec.run("create", "Bob's ticket", "-a", "Bob", dir: dir)
      result = TkxSpec.run("ready", "-a", "Alice", dir: dir)
      result.stdout.should contain(alice)
      result.stdout.should_not contain("Bob's ticket")
    end
  end

  it "filters by -T tag" do
    TkxSpec.in_tmp_dir do |dir|
      tagged = TkxSpec.run("create", "Tagged ticket", "--tags", "foo,bar", dir: dir).stdout
      TkxSpec.run("create", "Untagged ticket", dir: dir)
      result = TkxSpec.run("ready", "-T", "foo", dir: dir)
      result.stdout.should contain(tagged)
      result.stdout.should_not contain("Untagged ticket")
    end
  end

  it "rejects an unknown flag" do
    TkxSpec.in_tmp_dir do |dir|
      Dir.mkdir_p(TkxSpec.tickets_dir(dir))
      result = TkxSpec.run("ready", "--bogus-flag", dir: dir)
      result.success?.should be_false
      result.stderr.should contain("Unknown option: --bogus-flag")
    end
  end
end

describe "ticket blocked" do
  it "includes a ticket with an unclosed dep, showing the blocker" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "block-001", "Blocked ticket")
      TkxSpec.create_ticket(dir, "block-002", "Blocker ticket")
      TkxSpec.add_dep(dir, "block-001", "block-002")
      result = TkxSpec.run("blocked", dir: dir)
      result.success?.should be_true
      result.stdout.should contain("block-001")
      result.stdout.should contain("<- [block-002]")
    end
  end

  it "excludes a ticket whose deps are all closed" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "block-001", "Unblocked ticket")
      TkxSpec.create_ticket(dir, "block-002", "Closed blocker")
      TkxSpec.add_dep(dir, "block-001", "block-002")
      TkxSpec.set_status(dir, "block-002", "closed")
      result = TkxSpec.run("blocked", dir: dir)
      result.stdout.should_not contain("block-001")
    end
  end

  it "excludes closed tickets even if they have unclosed deps" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "block-001", "Closed blocked ticket")
      TkxSpec.create_ticket(dir, "block-002", "Blocker")
      TkxSpec.add_dep(dir, "block-001", "block-002")
      TkxSpec.set_status(dir, "block-001", "closed")
      result = TkxSpec.run("blocked", dir: dir)
      result.stdout.should_not contain("block-001")
    end
  end

  it "shows only the still-unclosed blockers, not closed ones" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "block-001", "Blocked ticket")
      TkxSpec.create_ticket(dir, "block-002", "Open blocker")
      TkxSpec.create_ticket(dir, "block-003", "Closed blocker")
      TkxSpec.add_dep(dir, "block-001", "block-002")
      TkxSpec.add_dep(dir, "block-001", "block-003")
      TkxSpec.set_status(dir, "block-003", "closed")
      result = TkxSpec.run("blocked", dir: dir)
      result.stdout.should contain("<- [block-002]")
      result.stdout.should_not contain("block-003")
    end
  end
end

describe "ticket closed" do
  it "shows recently closed tickets" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "done-0001", "Done ticket")
      TkxSpec.set_status(dir, "done-0001", "closed")
      result = TkxSpec.run("closed", dir: dir)
      result.success?.should be_true
      result.stdout.should contain("done-0001")
      result.stdout.should contain("[closed]")
    end
  end

  it "respects --limit=N" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "done-0001", "First done")
      TkxSpec.create_ticket(dir, "done-0002", "Second done")
      TkxSpec.set_status(dir, "done-0001", "closed")
      TkxSpec.set_status(dir, "done-0002", "closed")
      result = TkxSpec.run("closed", "--limit=1", dir: dir)
      lines = result.stdout.split("\n").reject(&.empty?)
      lines.size.should eq(1)
    end
  end

  it "rejects an unknown flag" do
    TkxSpec.in_tmp_dir do |dir|
      Dir.mkdir_p(TkxSpec.tickets_dir(dir))
      result = TkxSpec.run("closed", "--bogus-flag", dir: dir)
      result.success?.should be_false
      result.stderr.should contain("Unknown option: --bogus-flag")
    end
  end

  it "excludes open tickets" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "done-0001", "Open ticket")
      result = TkxSpec.run("closed", dir: dir)
      result.stdout.should_not contain("done-0001")
    end
  end
end
