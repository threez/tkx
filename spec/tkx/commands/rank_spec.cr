require "../../spec_helper"

# Ids in the order `ready` lists them (sorted by rank, then priority, then id).
private def listed_ids(dir : String) : Array(String)
  TkxSpec.run("ready", dir: dir).stdout.lines.map(&.split(' ').first)
end

describe "tkx rank" do
  it "moves a ticket to the top of its phase" do
    TkxSpec.in_tmp_dir do |dir|
      %w[a b c].each { |name| TkxSpec.create_ticket(dir, "t-000#{name}", "Ticket #{name}") }
      result = TkxSpec.run("rank", "t-000c", "top", dir: dir)
      result.success?.should be_true
      result.stdout.should eq("Ranked t-000c at position 1 of 3")
      listed_ids(dir).should eq(["t-000c", "t-000a", "t-000b"])
    end
  end

  it "moves a ticket down and up one step" do
    TkxSpec.in_tmp_dir do |dir|
      %w[a b c].each { |name| TkxSpec.create_ticket(dir, "t-000#{name}", "Ticket #{name}") }
      TkxSpec.run("rank", "t-000a", "down", dir: dir).success?.should be_true
      listed_ids(dir).should eq(["t-000b", "t-000a", "t-000c"])

      TkxSpec.run("rank", "t-000a", "up", dir: dir).success?.should be_true
      listed_ids(dir).should eq(["t-000a", "t-000b", "t-000c"])
    end
  end

  it "moves a ticket to the bottom and to an explicit position" do
    TkxSpec.in_tmp_dir do |dir|
      %w[a b c].each { |name| TkxSpec.create_ticket(dir, "t-000#{name}", "Ticket #{name}") }
      TkxSpec.run("rank", "t-000a", "bottom", dir: dir).success?.should be_true
      listed_ids(dir).should eq(["t-000b", "t-000c", "t-000a"])

      TkxSpec.run("rank", "t-000a", "2", dir: dir).success?.should be_true
      listed_ids(dir).should eq(["t-000b", "t-000a", "t-000c"])
    end
  end

  it "only reorders within the ticket's own phase" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "t-0001", "Backlog one")
      TkxSpec.create_ticket(dir, "t-0002", "Review one", status: "review")
      TkxSpec.create_ticket(dir, "t-0003", "Backlog two")
      TkxSpec.run("rank", "t-0003", "top", dir: dir).success?.should be_true
      TkxSpec.ticket_content(dir, "t-0002").should_not contain("rank:")
    end
  end

  it "rejects an unknown move or out-of-range position" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "t-0001", "One")
      TkxSpec.run("rank", "t-0001", "sideways", dir: dir).success?.should be_false
      result = TkxSpec.run("rank", "t-0001", "5", dir: dir)
      result.success?.should be_false
      result.stderr.should contain("invalid position '5'")
    end
  end

  it "shows usage when the move argument is missing" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "t-0001", "One")
      TkxSpec.run("rank", "t-0001", dir: dir).stderr.should contain("Usage:")
    end
  end
end
