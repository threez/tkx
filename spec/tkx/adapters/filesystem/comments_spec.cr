require "../../../spec_helper"

describe Tkx::Adapters::Filesystem::Comments do
  it "returns an empty array when there is no Notes section" do
    Tkx::Adapters::Filesystem::Comments.new("---\nid: x\n---\n# Title\n").parse.should eq([] of Tkx::Ticket::Note)
  end

  it "parses a single note" do
    content = "# Title\n\n## Notes\n\n**2024-01-01T00:00:00Z**\n\nFirst note\n"
    notes = Tkx::Adapters::Filesystem::Comments.new(content).parse
    notes.size.should eq(1)
    notes[0].timestamp.should eq("2024-01-01T00:00:00Z")
    notes[0].body.should eq("First note")
  end

  it "parses multiple notes under one header" do
    content = "# Title\n\n## Notes\n\n**2024-01-01T00:00:00Z**\n\nFirst\n\n**2024-01-02T00:00:00Z**\n\nSecond\n"
    notes = Tkx::Adapters::Filesystem::Comments.new(content).parse
    notes.size.should eq(2)
    notes[0].body.should eq("First")
    notes[1].body.should eq("Second")
  end

  it "preserves multi-line note bodies" do
    content = "# Title\n\n## Notes\n\n**2024-01-01T00:00:00Z**\n\nLine one\nLine two\n"
    notes = Tkx::Adapters::Filesystem::Comments.new(content).parse
    notes[0].body.should eq("Line one\nLine two")
  end

  it "stops at the next '## ' section" do
    content = "# Title\n\n## Notes\n\n**2024-01-01T00:00:00Z**\n\nA note\n\n## Unrelated\n\nOther stuff\n"
    notes = Tkx::Adapters::Filesystem::Comments.new(content).parse
    notes.size.should eq(1)
    notes[0].body.should eq("A note")
  end

  it "round-trips a note body that itself contains a '## ' heading line" do
    content = "# Title\n\n## Notes\n\n**2024-01-01T00:00:00Z**\n\nFirst note\n"
    note = Tkx::Ticket::Note.new("2024-01-02T00:00:00Z", "Some intro text\n\n## Something\n\nmore note text")

    updated = Tkx::Adapters::Filesystem::Comments.new(content).set_notes([Tkx::Ticket::Note.new("2024-01-01T00:00:00Z", "First note"), note])
    reparsed = Tkx::Adapters::Filesystem::Comments.new(updated).parse

    reparsed.size.should eq(2)
    reparsed[1].body.should eq(note.body)
  end

  it "handles an empty note body" do
    content = "# Title\n\n## Notes\n\n**2024-01-01T00:00:00Z**\n\n"
    notes = Tkx::Adapters::Filesystem::Comments.new(content).parse
    notes.size.should eq(1)
    notes[0].body.should eq("")
  end

  describe "#set_notes" do
    it "edits a note's body in place, preserving its timestamp and the other notes" do
      content = "# Title\n\n## Notes\n\n**2024-01-01T00:00:00Z**\n\nFirst\n\n**2024-01-02T00:00:00Z**\n\nSecond\n"
      notes = Tkx::Adapters::Filesystem::Comments.new(content).parse
      notes[0] = Tkx::Ticket::Note.new(notes[0].timestamp, "Edited first")

      updated = Tkx::Adapters::Filesystem::Comments.new(content).set_notes(notes)
      reparsed = Tkx::Adapters::Filesystem::Comments.new(updated).parse
      reparsed.size.should eq(2)
      reparsed[0].timestamp.should eq("2024-01-01T00:00:00Z")
      reparsed[0].body.should eq("Edited first")
      reparsed[1].body.should eq("Second")
    end

    it "deletes one note while keeping the others and the header" do
      content = "# Title\n\n## Notes\n\n**2024-01-01T00:00:00Z**\n\nFirst\n\n**2024-01-02T00:00:00Z**\n\nSecond\n"
      notes = Tkx::Adapters::Filesystem::Comments.new(content).parse
      notes.delete_at(0)

      updated = Tkx::Adapters::Filesystem::Comments.new(content).set_notes(notes)
      updated.should contain("## Notes")
      reparsed = Tkx::Adapters::Filesystem::Comments.new(updated).parse
      reparsed.size.should eq(1)
      reparsed[0].body.should eq("Second")
    end

    it "removes the '## Notes' header entirely once the last note is deleted" do
      content = "# Title\n\nDescription\n\n## Notes\n\n**2024-01-01T00:00:00Z**\n\nOnly note\n"
      updated = Tkx::Adapters::Filesystem::Comments.new(content).set_notes([] of Tkx::Ticket::Note)
      updated.should_not contain("## Notes")
      updated.should contain("# Title")
      updated.should contain("Description")
      Tkx::Adapters::Filesystem::Comments.new(updated).parse.should eq([] of Tkx::Ticket::Note)
    end

    it "preserves a later section when deleting the only note" do
      content = "# Title\n\n## Notes\n\n**2024-01-01T00:00:00Z**\n\nOnly note\n\n## Later\n\nKept\n"
      updated = Tkx::Adapters::Filesystem::Comments.new(content).set_notes([] of Tkx::Ticket::Note)
      updated.should_not contain("## Notes")
      updated.should contain("## Later")
      updated.should contain("Kept")
    end

    it "adds a fresh header when editing into a ticket that had no notes yet" do
      content = "# Title\n\nDescription\n"
      note = Tkx::Ticket::Note.new("2024-01-01T00:00:00Z", "New note")
      updated = Tkx::Adapters::Filesystem::Comments.new(content).set_notes([note])
      updated.should contain("## Notes")
      Tkx::Adapters::Filesystem::Comments.new(updated).parse.should eq([note])
    end
  end
end
