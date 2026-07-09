require "./spec_helper"

describe "partial ID resolution" do
  it "matches an exact id" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "abc-1234", "Test ticket")
      result = TkxSpec.run("show", "abc-1234", dir: dir)
      result.success?.should be_true
      result.stdout.should contain("id: abc-1234")
    end
  end

  it "matches by suffix, prefix, or interior substring" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "abc-1234", "Test ticket")

      TkxSpec.run("show", "1234", dir: dir).stdout.should contain("id: abc-1234")
      TkxSpec.run("show", "abc", dir: dir).stdout.should contain("id: abc-1234")
      TkxSpec.run("show", "c-12", dir: dir).stdout.should contain("id: abc-1234")
    end
  end

  it "prefers an exact match over an ambiguous substring match" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "abc", "Short ID ticket")
      TkxSpec.create_ticket(dir, "abc-1234", "Long ID ticket")

      result = TkxSpec.run("show", "abc", dir: dir)
      result.success?.should be_true
      result.stdout.should contain("id: abc")
      result.stdout.should contain("Short ID ticket")
    end
  end

  it "fails as ambiguous when a substring matches multiple tickets and none is exact" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "abc-1234", "First ticket")
      TkxSpec.create_ticket(dir, "abc-5678", "Second ticket")

      result = TkxSpec.run("show", "abc", dir: dir)
      result.success?.should be_false
      result.stderr.should contain("Error: ambiguous ID 'abc' matches multiple tickets")
    end
  end

  it "fails with a clear error when nothing matches" do
    TkxSpec.in_tmp_dir do |dir|
      Dir.mkdir_p(TkxSpec.tickets_dir(dir))
      result = TkxSpec.run("show", "nonexistent", dir: dir)
      result.success?.should be_false
      result.stderr.should contain("Error: ticket 'nonexistent' not found")
    end
  end

  it "resolves partial ids for both arguments of dep" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "dep-aaaa", "Main")
      TkxSpec.create_ticket(dir, "dep-bbbb", "Dependency")

      result = TkxSpec.run("dep", "aaaa", "bbbb", dir: dir)
      result.success?.should be_true
      TkxSpec.ticket_content(dir, "dep-aaaa").should match(/^deps: \[dep-bbbb\]/m)
    end
  end

  it "resolves partial ids for both arguments of link" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "link-cccc", "First")
      TkxSpec.create_ticket(dir, "link-dddd", "Second")

      result = TkxSpec.run("link", "cccc", "dddd", dir: dir)
      result.success?.should be_true
      TkxSpec.ticket_content(dir, "link-cccc").should match(/^links: \[link-dddd\]/m)
    end
  end

  it "resolves a partial id for the status command" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "test-9999", "Test ticket")
      result = TkxSpec.run("status", "9999", "in_progress", dir: dir)
      result.success?.should be_true
      TkxSpec.ticket_content(dir, "test-9999").should contain("status: in_progress")
    end
  end

  it "trims leading/trailing whitespace from an id argument before matching" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "ws-0001", "Whitespace-padded lookup")
      result = TkxSpec.run("show", " ws-0001 ", dir: dir)
      result.success?.should be_true
      result.stdout.should contain("id: ws-0001")
    end
  end
end
