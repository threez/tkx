require "../../spec_helper"

describe "tkx estimate" do
  it "stores story points in the frontmatter" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "test-0001", "Test ticket")
      result = TkxSpec.run("estimate", "test-0001", "5", dir: dir)
      result.success?.should be_true
      result.stdout.should eq("Updated test-0001 estimate -> 5")
      TkxSpec.ticket_content(dir, "test-0001").should match(/^estimate: 5$/m)
    end
  end

  it "rejects points outside the Fibonacci set" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "test-0001", "Test ticket")
      result = TkxSpec.run("estimate", "test-0001", "4", dir: dir)
      result.success?.should be_false
      result.stderr.should contain("invalid estimate '4'")
      result.stderr.should contain("1 2 3 5 8 13")
      TkxSpec.ticket_content(dir, "test-0001").should_not contain("estimate:")
    end
  end

  it "clears the estimate with 'none'" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "test-0001", "Test ticket", estimate: 8)
      result = TkxSpec.run("estimate", "test-0001", "none", dir: dir)
      result.success?.should be_true
      result.stdout.should eq("Updated test-0001 estimate -> none")
      TkxSpec.run("query", dir: dir).stdout.should_not contain("\"estimate\":\"8\"")
    end
  end

  it "shows usage when the points argument is missing" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "test-0001", "Test ticket")
      result = TkxSpec.run("estimate", "test-0001", dir: dir)
      result.success?.should be_false
      result.stderr.should contain("Usage:")
    end
  end

  it "is accepted by create via --estimate" do
    TkxSpec.in_tmp_dir do |dir|
      result = TkxSpec.run("create", "Sized", "--estimate", "3", dir: dir)
      result.success?.should be_true
      TkxSpec.ticket_content(dir, result.stdout).should match(/^estimate: 3$/m)
    end
  end

  it "rejects an invalid --estimate on create without creating a ticket" do
    TkxSpec.in_tmp_dir do |dir|
      result = TkxSpec.run("create", "Sized", "--estimate", "4", dir: dir)
      result.success?.should be_false
      result.stderr.should contain("invalid estimate '4'")
      Dir.glob(File.join(TkxSpec.tickets_dir(dir), "*.md")).should be_empty
    end
  end
end
