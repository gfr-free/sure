# Reads a JSON object out of a chat completion that may not be clean JSON.
#
# Models without a response-format constraint (JSON_MODE_NONE, local runtimes)
# wrap their answer in markdown fences, leave a fence unclosed, or put it after
# (or, when cut off, inside) a <think> block. The strategies run from most to
# least specific; the last one takes the outermost braces.
#
# Includers name the top-level array key their answer carries (json_root_key)
# and may raise a different error class when nothing parses.
module Provider::Openai::Concerns::JsonResponseParsing
  extend ActiveSupport::Concern

  private
    def parse_json_flexibly(raw)
      return {} if raw.blank?

      cleaned = strip_thinking_tags(raw)
      JSON.parse(cleaned)
    rescue JSON::ParserError
      # Closed markdown code blocks (```json ... ```), last one first
      if cleaned =~ /```(?:json)?\s*(\{[\s\S]*?\})\s*```/m
        cleaned.scan(/```(?:json)?\s*(\{[\s\S]*?\})\s*```/m).flatten.reverse_each do |match|
          return JSON.parse(match)
        rescue JSON::ParserError
          next
        end
      end

      # Unclosed code block: thinking models often forget the closing fence
      if cleaned =~ /```(?:json)?\s*(\{[\s\S]*\})\s*$/m
        begin
          return JSON.parse($1)
        rescue JSON::ParserError
          nil
        end
      end

      # An object that starts with the expected root key
      if cleaned =~ /(\{"#{Regexp.escape(json_root_key)}"\s*:\s*\[[\s\S]*\]\s*\})/m
        matches = cleaned.scan(/(\{"#{Regexp.escape(json_root_key)}"\s*:\s*\[[\s\S]*?\]\s*\})/m).flatten
        matches.reverse_each do |match|
          return JSON.parse(match)
        rescue JSON::ParserError
          next
        end

        begin
          return JSON.parse($1)
        rescue JSON::ParserError
          nil
        end
      end

      # Any object at all
      if cleaned =~ /(\{[\s\S]*\})/m
        begin
          return JSON.parse($1)
        rescue JSON::ParserError
          nil
        end
      end

      raise json_parse_error_class, "Could not parse JSON from response: #{raw.truncate(200)}"
    end

    # Thinking models (e.g. Qwen-thinking) reason inside <think>...</think>
    # before answering. Keep what follows the block; when nothing follows or
    # the block never closes (cut off), the answer may be the end of the block.
    def strip_thinking_tags(raw)
      if raw.include?("<think>")
        if raw =~ /<\/think>\s*([\s\S]*)/m
          after_thinking = $1.strip
          return after_thinking if after_thinking.present?
        end

        return $1 if raw =~ /<think>([\s\S]*)/m
      end
      raw
    end

    def json_parse_error_class
      Provider::Openai::ResponseFormatError
    end
end
