# frozen_string_literal: true

require 'json'

# Decodes the newline-delimited JSON log streamed by a morph run.
module MorphCLI
  # Joins newline-delimited JSON chunks. A chunk with no newline stays in the
  # remainder. Treating that chunk as a finished line, or replacing the buffer
  # with it, drops or mis-parses a line that was split across reads.
  def self.complete_lines(buffer, chunk)
    parts = "#{buffer}#{chunk}".split("\n", -1)
    remainder = parts.pop || ''
    [parts, remainder]
  end

  # Counts for one run: whether any log line arrived, whether the scraper
  # itself wrote to stdout or stderr, and whether the server sent internalerr.
  def self.fresh_run_state
    { saw_line: false, scraper_output: false, server_error: false }
  end

  # stdout and stderr are the scraper's own output. internalerr is the server
  # saying the run went wrong, which is not a successful silent scraper.
  def self.note_line(state, stream)
    return unless stream

    state[:saw_line] = true
    state[:scraper_output] = true if %w[stdout stderr].include?(stream)
    state[:server_error] = true if stream == 'internalerr'
  end

  # Appends one chunk and records every complete line it finishes.
  def self.consume_chunk(buffer, chunk, state)
    lines, remainder = complete_lines(buffer, chunk)
    lines.each { |line| note_line(state, log(line)) }
    remainder
  end

  # Records a last line that the server did not terminate with a newline.
  def self.finish_stream(buffer, state)
    note_line(state, log(buffer)) unless buffer.empty?
    state
  end

  # What to tell the user when a run returns a body with no log lines.
  def self.empty_run_warning(base_url)
    "The server at #{base_url} didn't send anything back. Something has probably gone wrong on the Morph server."
  end

  # Writes the line to the local stdout/stderr and returns the name of the
  # stream it came from.
  def self.log(line)
    return if line.empty?

    parsed = JSON.parse(line)
    output = case parsed['stream']
             when 'stdout', 'internalout'
               $stdout
             when 'stderr', 'internalerr'
               $stderr
             else
               raise 'Unknown stream'
             end

    output.puts parsed['text']
    parsed['stream']
  end
end
