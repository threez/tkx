require "../spec_helper"

private def doc_for(status : String = "open", extra : String = "") : Tkx::Adapters::Filesystem::TicketDocument
  Tkx::Adapters::Filesystem::TicketDocument.new(<<-MD)
    ---
    id: t-0001
    status: #{status}
    deps: []
    links: []
    created: 2024-01-01T00:00:00Z
    type: task
    priority: 2
    #{extra}---
    # Title

    Body
    MD
end

describe "Ticket phases" do
  it "lists the five phases in lifecycle order with board labels" do
    Tkx::Ticket::PHASES.map(&.last).to_a.should eq(%w[backlog ready in_progress review done])
    Tkx::Ticket::STATUSES.to_a.should eq(%w[open ready in_progress review closed])
  end

  it "maps statuses to labels and passes unknown ones through" do
    Tkx::Ticket.phase_label("open").should eq("backlog")
    Tkx::Ticket.phase_label("closed").should eq("done")
    Tkx::Ticket.phase_label("review").should eq("review")
    Tkx::Ticket.phase_label("weird").should eq("weird")
  end

  it "normalizes the backlog and done aliases" do
    Tkx::Ticket.normalize_status("backlog").should eq("open")
    Tkx::Ticket.normalize_status("done").should eq("closed")
    Tkx::Ticket.normalize_status("review").should eq("review")
  end
end

describe "Ticket#sort_key" do
  it "orders by rank, then priority, then id, with unranked last" do
    ticket = ->(id : String, priority : String, rank : Int32?) {
      Tkx::Ticket.new(
        id: id, status: "open", title: id, body: "", deps: [] of String, links: [] of String,
        priority: priority, assignee: "", tags: [] of String, parent: nil, external_ref: "",
        type: "task", notes: [] of Tkx::Ticket::Note, raw_fields: {} of String => String,
        created: "", rank: rank)
    }

    tickets = [ticket.call("c", "0", nil), ticket.call("b", "2", 1), ticket.call("a", "4", 2), ticket.call("d", "1", nil)]
    tickets.sort_by(&.sort_key).map(&.id).should eq(%w[b a c d])
  end
end

describe "TicketDocument estimate and rank" do
  it "reads estimate and rank from the frontmatter" do
    ticket = doc_for(extra: "estimate: 5\nrank: 3\n").to_model
    ticket.estimate.should eq(5)
    ticket.rank.should eq(3)
  end

  it "defaults both to nil for tickets written before they existed" do
    ticket = doc_for.to_model
    ticket.estimate.should be_nil
    ticket.rank.should be_nil
  end

  it "ignores a non-numeric estimate instead of raising" do
    doc_for(extra: "estimate: lots\n").to_model.estimate.should be_nil
  end

  it "writes estimate and rank back, and adds no blank lines when they were never set" do
    untouched = doc_for
    untouched.apply(untouched.to_model).should_not contain("estimate:")
    untouched.apply(untouched.to_model).should_not contain("rank:")

    doc = doc_for
    ticket = doc.to_model
    ticket.estimate = 8
    ticket.rank = 1
    updated = doc.apply(ticket)
    updated.should match(/^estimate: 8$/m)
    updated.should match(/^rank: 1$/m)
  end

  it "reads a legacy 'done' status as closed" do
    doc_for("done").to_model.status.should eq("closed")
  end
end
