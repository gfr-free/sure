# Runs samples through the LLM in batches sized for the runner's feature
# (Eval::GenerationClient.batch_size_for). The including runner defines
# feature and process_batch(batch_samples), which builds the
# provider call and passes it to record_batch_call, plus
# record_batch_results(batch_samples, data, per_sample_latency) and
# record_batch_errors(batch_samples, error, per_sample_latency).
module Eval::Runners::BatchedLlmCalls
  protected
    def process_samples
      all_samples = samples.to_a
      batch_size = Eval::GenerationClient.batch_size_for(provider, feature)
      log_progress("Processing #{all_samples.size} samples in batches of #{batch_size}")

      all_samples.each_slice(batch_size).with_index do |batch, batch_idx|
        log_progress("Processing batch #{batch_idx + 1}/#{(all_samples.size.to_f / batch_size).ceil}")
        process_batch(batch)
      end
    end

  private
    # Times the provider call in the block and records each sample's result,
    # or the error for every sample, with the latency split evenly over the batch.
    def record_batch_call(batch_samples)
      start_time = Time.current

      begin
        response = yield

        latency_ms = ((Time.current - start_time) * 1000).to_i
        per_sample_latency = latency_ms / batch_samples.size

        if response.success?
          record_batch_results(batch_samples, response.data, per_sample_latency)
        else
          record_batch_errors(batch_samples, response.error, per_sample_latency)
        end
      rescue => e
        latency_ms = ((Time.current - start_time) * 1000).to_i
        per_sample_latency = latency_ms / batch_samples.size
        record_batch_errors(batch_samples, e, per_sample_latency)
      end
    end
end
