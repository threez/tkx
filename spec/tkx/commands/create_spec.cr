require "../../spec_helper"

private ID_PATTERN = /^[a-z0-9]+-[a-z0-9]{4}$/

describe "ticket create" do
  it "creates a basic ticket with a title, printing the new ID" do
    TkxSpec.in_tmp_dir do |dir|
      result = TkxSpec.run("create", "My first ticket", dir: dir)
      result.success?.should be_true
      result.stdout.should match(ID_PATTERN)
      TkxSpec.ticket_content(dir, result.stdout).should contain("# My first ticket")
    end
  end

  it "defaults the title to Untitled" do
    TkxSpec.in_tmp_dir do |dir|
      result = TkxSpec.run("create", dir: dir)
      result.success?.should be_true
      TkxSpec.ticket_content(dir, result.stdout).should contain("# Untitled")
    end
  end

  it "initializes the tickets directory on demand" do
    TkxSpec.in_tmp_dir do |dir|
      Dir.exists?(TkxSpec.tickets_dir(dir)).should be_false
      result = TkxSpec.run("create", "First ticket", dir: dir)
      result.success?.should be_true
      Dir.exists?(TkxSpec.tickets_dir(dir)).should be_true
    end
  end

  it "sets sensible defaults: status open, priority 2, type task, empty deps/links" do
    TkxSpec.in_tmp_dir do |dir|
      result = TkxSpec.run("create", "Defaults", dir: dir)
      content = TkxSpec.ticket_content(dir, result.stdout)
      content.should contain("status: open")
      content.should contain("priority: 2")
      content.should contain("type: task")
      content.should contain("deps: []")
      content.should contain("links: []")
      content.should match(/created: \d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z/)
    end
  end

  it "accepts description, type, priority, assignee, and external-ref" do
    TkxSpec.in_tmp_dir do |dir|
      result = TkxSpec.run("create", "Full", "-d", "the description", "-t", "bug", "-p", "0",
        "-a", "Jane Doe", "--external-ref", "JIRA-123", dir: dir)
      content = TkxSpec.ticket_content(dir, result.stdout)
      content.should contain("the description")
      content.should contain("type: bug")
      content.should contain("priority: 0")
      content.should contain("assignee: Jane Doe")
      content.should contain("external-ref: JIRA-123")
    end
  end

  it "renders design and acceptance criteria sections" do
    TkxSpec.in_tmp_dir do |dir|
      result = TkxSpec.run("create", "Story", "--design", "Use microservices",
        "--acceptance", "Should pass all tests", dir: dir)
      content = TkxSpec.ticket_content(dir, result.stdout)
      content.should contain("## Design")
      content.should contain("Use microservices")
      content.should contain("## Acceptance Criteria")
      content.should contain("Should pass all tests")
    end
  end

  it "renders comma-separated tags as a bracketed list" do
    TkxSpec.in_tmp_dir do |dir|
      result = TkxSpec.run("create", "Tagged", "--tags", "ui,backend,urgent", dir: dir)
      TkxSpec.ticket_content(dir, result.stdout).should contain("tags: [ui, backend, urgent]")
    end
  end

  it "resolves --parent to a full ticket id" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "parent-001", "Parent ticket")
      result = TkxSpec.run("create", "Child ticket", "--parent", "parent-001", dir: dir)
      TkxSpec.ticket_content(dir, result.stdout).should contain("parent: parent-001")
    end
  end

  it "resolves --parent via partial id match" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "parent-001", "Parent ticket")
      result = TkxSpec.run("create", "Child ticket", "--parent", "arent-00", dir: dir)
      result.success?.should be_true
      TkxSpec.ticket_content(dir, result.stdout).should contain("parent: parent-001")
    end
  end

  it "fails with a clear error when --parent doesn't resolve" do
    TkxSpec.in_tmp_dir do |dir|
      result = TkxSpec.run("create", "Orphan", "--parent", "nonexistent", dir: dir)
      result.success?.should be_false
      result.stderr.should contain("Error: ticket 'nonexistent' not found")
    end
  end

  it "rejects unknown flags" do
    TkxSpec.in_tmp_dir do |dir|
      result = TkxSpec.run("create", "Title", "--bogus-flag", dir: dir)
      result.success?.should be_false
      result.stderr.should contain("Unknown option: --bogus-flag")
    end
  end

  it "rejects a flag with no value after it" do
    TkxSpec.in_tmp_dir do |dir|
      result = TkxSpec.run("create", "Title", "-d", dir: dir)
      result.success?.should be_false
      result.stderr.should contain("Error: option '-d' requires a value")
    end
  end

  it "omits assignee when git has no configured user.name (sandboxed HOME, no repo)" do
    TkxSpec.in_tmp_dir do |dir|
      result = TkxSpec.run("create", "Assigned by git", dir: dir, env: {"HOME" => dir})
      TkxSpec.ticket_content(dir, result.stdout).should_not contain("assignee:")
    end
  end

  it "defaults assignee to git's configured user.name when set" do
    TkxSpec.in_tmp_dir do |dir|
      Process.run("git", ["init", "-q"], chdir: dir)
      Process.run("git", ["config", "user.name", "Repo Local Name"], chdir: dir)
      result = TkxSpec.run("create", "Assigned by git", dir: dir, env: {"HOME" => dir})
      TkxSpec.ticket_content(dir, result.stdout).should contain("assignee: Repo Local Name")
    end
  end

  it "-a overrides the git-derived assignee" do
    TkxSpec.in_tmp_dir do |dir|
      result = TkxSpec.run("create", "Explicit assignee", "-a", "Override Name", dir: dir)
      TkxSpec.ticket_content(dir, result.stdout).should contain("assignee: Override Name")
    end
  end

  it "generates ids matching <prefix>-<4 alphanumeric chars>" do
    TkxSpec.in_tmp_dir do |dir|
      result = TkxSpec.run("create", "Whatever", dir: dir)
      result.stdout.should match(ID_PATTERN)
    end
  end
end
