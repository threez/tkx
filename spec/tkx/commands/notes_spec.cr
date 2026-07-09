require "../../spec_helper"

describe "tkx add-note" do
  it "adds a note and reports success" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "note-0001", "Test ticket")
      result = TkxSpec.run("add-note", "note-0001", "This is my note", dir: dir)
      result.success?.should be_true
      result.stdout.should eq("Note added to note-0001")

      content = TkxSpec.ticket_content(dir, "note-0001")
      content.should contain("## Notes")
      content.should contain("This is my note")
    end
  end

  it "stamps the note with an ISO8601 timestamp" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "note-0001", "Test ticket")
      TkxSpec.run("add-note", "note-0001", "Timestamped note", dir: dir)

      content = TkxSpec.ticket_content(dir, "note-0001")
      content.should match(/\*\*\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z\*\*/)
    end
  end

  it "supports multiple notes under a single Notes header" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "note-0001", "Test ticket")
      TkxSpec.run("add-note", "note-0001", "First note", dir: dir)
      TkxSpec.run("add-note", "note-0001", "Second note", dir: dir)

      content = TkxSpec.ticket_content(dir, "note-0001")
      content.should contain("First note")
      content.should contain("Second note")
      content.split("## Notes").size.should eq(2) # exactly one header
    end
  end

  it "does not duplicate the Notes header when one already exists" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "note-0001", "Test ticket")
      TkxSpec.add_notes_section(dir, "note-0001")

      result = TkxSpec.run("add-note", "note-0001", "Additional note", dir: dir)
      result.success?.should be_true

      content = TkxSpec.ticket_content(dir, "note-0001")
      content.should contain("Additional note")
      content.split("## Notes").size.should eq(2)
    end
  end

  it "accepts an empty string note, adding just the header and timestamp" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "note-0001", "Test ticket")
      result = TkxSpec.run("add-note", "note-0001", "", dir: dir)
      result.success?.should be_true
      result.stdout.should eq("Note added to note-0001")
      TkxSpec.ticket_content(dir, "note-0001").should contain("## Notes")
    end
  end

  it "reads the note from stdin when no text argument is given" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "note-0001", "Test ticket")
      result = TkxSpec.run("add-note", "note-0001", dir: dir, stdin: "piped note text")
      result.success?.should be_true
      TkxSpec.ticket_content(dir, "note-0001").should contain("piped note text")
    end
  end

  it "strips trailing newlines from piped stdin instead of leaving blank lines" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "note-0001", "Test ticket")
      TkxSpec.run("add-note", "note-0001", dir: dir, stdin: "piped note text\n\n\n")

      content = TkxSpec.ticket_content(dir, "note-0001")
      content.should contain("piped note text")
      content.should_not contain("piped note text\n\n\n")
      # No run of 3+ consecutive newlines (i.e. 2+ blank lines) anywhere.
      content.should_not match(/\n{3,}/)
    end
  end

  it "fails for a non-existent ticket id" do
    TkxSpec.in_tmp_dir do |dir|
      Dir.mkdir_p(TkxSpec.tickets_dir(dir))
      result = TkxSpec.run("add-note", "nonexistent", "My note", dir: dir)
      result.success?.should be_false
      result.stderr.should contain("Error: ticket 'nonexistent' not found")
    end
  end

  it "resolves a partial id" do
    TkxSpec.in_tmp_dir do |dir|
      TkxSpec.create_ticket(dir, "note-0001", "Test ticket")
      result = TkxSpec.run("add-note", "0001", "Partial ID note", dir: dir)
      result.success?.should be_true
      result.stdout.should eq("Note added to note-0001")
    end
  end

  # The "interactive terminal, no note provided" error path requires
  # STDIN.tty? to be true. TkxSpec.run always redirects stdin (to a string
  # or Process::Redirect::Close), so it's never a TTY under this harness --
  # that branch can't be exercised via subprocess spawning here.
end
