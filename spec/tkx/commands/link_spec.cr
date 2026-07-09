require "../../spec_helper"

describe "ticket link" do
  it "links two tickets symmetrically" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "link-0001", "First")
      TkxSpec.create_ticket(dir, "link-0002", "Second")

      result = TkxSpec.run("link", "link-0001", "link-0002", dir: dir)
      result.success?.should be_true
      result.stdout.should contain("Added 2 link(s) between 2 tickets")
      TkxSpec.ticket_content(dir, "link-0001").should match(/links: \[.*link-0002.*\]/)
      TkxSpec.ticket_content(dir, "link-0002").should match(/links: \[.*link-0001.*\]/)
    end
  end

  it "links three tickets pairwise in one call" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "link-0001", "First")
      TkxSpec.create_ticket(dir, "link-0002", "Second")
      TkxSpec.create_ticket(dir, "link-0003", "Third")

      result = TkxSpec.run("link", "link-0001", "link-0002", "link-0003", dir: dir)
      result.success?.should be_true
      result.stdout.should contain("Added 6 link(s) between 3 tickets")

      TkxSpec.ticket_content(dir, "link-0001").should contain("link-0002")
      TkxSpec.ticket_content(dir, "link-0001").should contain("link-0003")
      TkxSpec.ticket_content(dir, "link-0002").should contain("link-0001")
      TkxSpec.ticket_content(dir, "link-0002").should contain("link-0003")
      TkxSpec.ticket_content(dir, "link-0003").should contain("link-0001")
      TkxSpec.ticket_content(dir, "link-0003").should contain("link-0002")
    end
  end

  it "is idempotent when the link already exists" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "link-0001", "First")
      TkxSpec.create_ticket(dir, "link-0002", "Second")
      TkxSpec.link(dir, "link-0001", "link-0002")

      result = TkxSpec.run("link", "link-0001", "link-0002", dir: dir)
      result.success?.should be_true
      result.stdout.should eq("All links already exist")
    end
  end

  it "only adds the links that are actually missing" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "link-0001", "First")
      TkxSpec.create_ticket(dir, "link-0002", "Second")
      TkxSpec.create_ticket(dir, "link-0003", "Third")
      TkxSpec.link(dir, "link-0001", "link-0002")

      result = TkxSpec.run("link", "link-0001", "link-0002", "link-0003", dir: dir)
      result.success?.should be_true
      result.stdout.should contain("Added 4 link(s) between 3 tickets")
    end
  end

  it "fails clearly when a ticket id doesn't resolve" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "link-0001", "First")

      result = TkxSpec.run("link", "link-0001", "nonexistent", dir: dir)
      result.success?.should be_false
      result.stderr.should contain("Error: ticket 'nonexistent' not found")
    end
  end

  it "resolves partial ids" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "link-cccc", "First")
      TkxSpec.create_ticket(dir, "link-dddd", "Second")

      result = TkxSpec.run("link", "cccc", "dddd", dir: dir)
      result.success?.should be_true
      TkxSpec.ticket_content(dir, "link-cccc").should contain("link-dddd")
    end
  end
end

describe "ticket unlink" do
  it "removes a symmetric link from both sides" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "link-0001", "First")
      TkxSpec.create_ticket(dir, "link-0002", "Second")
      TkxSpec.link(dir, "link-0001", "link-0002")

      result = TkxSpec.run("unlink", "link-0001", "link-0002", dir: dir)
      result.success?.should be_true
      result.stdout.should eq("Removed link: link-0001 <-> link-0002")
      TkxSpec.ticket_content(dir, "link-0001").should_not contain("link-0002")
      TkxSpec.ticket_content(dir, "link-0002").should_not contain("link-0001")
    end
  end

  it "fails (exit code) but still prints to stdout when the link doesn't exist" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "link-0001", "First")
      TkxSpec.create_ticket(dir, "link-0002", "Second")

      result = TkxSpec.run("unlink", "link-0001", "link-0002", dir: dir)
      result.success?.should be_false
      result.stdout.should eq("Link not found")
    end
  end

  it "fails clearly when a ticket id doesn't resolve" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "link-0001", "First")

      result = TkxSpec.run("unlink", "link-0001", "nonexistent", dir: dir)
      result.success?.should be_false
      result.stderr.should contain("Error: ticket 'nonexistent' not found")
    end
  end

  it "uses exact element matching, not substring matching" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "link-1", "One")
      TkxSpec.create_ticket(dir, "link-10", "Ten")
      TkxSpec.link(dir, "link-1", "link-10")

      # "link-1" is a substring of "link-10" but is not itself linked to
      # anything (it's the *other* side of the real link) -- unlinking a
      # ticket from itself here must not fuzzy-match the real link.
      result = TkxSpec.run("unlink", "link-1", "link-1", dir: dir)
      result.stdout.should eq("Link not found")

      # The real link is untouched.
      TkxSpec.ticket_content(dir, "link-1").should contain("link-10")
    end
  end
end
