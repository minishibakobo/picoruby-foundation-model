class FoundationModelTest < Picotest::Test
  def setup
    ENV["FAKE_UNAVAILABLE"] = ""
  end

  def message_of
    yield
    nil
  rescue => e
    e.message
  end

  def test_generate_returns_the_reply
    assert_equal("こんにちは", FoundationModel.generate("echo こんにちは"))
  end

  def test_generate_and_a_session_need_apple_intelligence
    ENV["FAKE_UNAVAILABLE"] = "deviceNotEligible"
    assert_raise(FoundationModel::UnavailableError) { FoundationModel.generate("echo a") }
    assert_equal("Apple Intelligence unavailable: deviceNotEligible", message_of { FoundationModel::Session.new })
    assert_equal("deviceNotEligible", FoundationModel._availability_reason)
  end

  def test_availability_reason_is_nil_when_the_model_is_ready
    assert_nil(FoundationModel._availability_reason)
  end

  def test_a_session_passes_its_instructions_and_keeps_its_turns
    session = FoundationModel::Session.new(instructions: "be short")
    session.respond("echo a")
    assert_equal("be short|2|0", session.respond("turns"))
    assert_equal("none|1|0", FoundationModel::Session.new.respond("turns"))
  end

  def test_respond_sends_no_spec
    assert_equal("none", FoundationModel::Session.new.respond("spec"))
  end

  def test_timeout_ms_reaches_the_model_call
    session = FoundationModel::Session.new
    assert_equal("none|1|5000", session.respond("turns", timeout_ms: 5000))
    assert_equal({ "none|2|70" => "" }, session.choose("turns", { "a" => "b" }, timeout_ms: 70))
  end

  def test_a_failed_call_raises_generation_error_and_the_session_stays_usable
    session = FoundationModel::Session.new
    assert_raise(FoundationModel::GenerationError) { session.respond("fail broken") }
    assert_equal("broken", message_of { session.respond("fail broken") })
    assert_equal("refused", message_of { session.respond("reject refused") })
    assert_equal("ok", session.respond("echo ok"))
  end

  def test_an_elapsed_timeout_raises_timeout_error
    session = FoundationModel::Session.new
    assert_raise(FoundationModel::TimeoutError) { session.respond("late no reply") }
    assert_equal("no reply", message_of { session.respond("late no reply") })
  end

  def test_the_error_classes
    assert_equal(FoundationModel::GenerationError, FoundationModel::TimeoutError.superclass)
    assert_equal(RuntimeError, FoundationModel::GenerationError.superclass)
    assert_equal(StandardError, FoundationModel::UnavailableError.superclass)
  end

  def test_choose_sends_a_field_as_text_and_a_list_as_choices
    sent = nil
    session = FoundationModel::Session.new
    spec = { "say" => "a short reply", "mood" => ["happy", "sad"] }
    sent = session.choose("spec", spec)
    assert_equal({ "say" => "text\ta short reply", "mood" => "enum\thappy\tsad" }, sent)
  end

  def test_choose_returns_the_value_of_each_field
    session = FoundationModel::Session.new
    reply = session.choose("echo say\tこんにちは。\nmood\nnote\ta\tb", { "say" => "a reply" })
    assert_equal({ "say" => "こんにちは。", "mood" => "", "note" => "a\tb" }, reply)
  end

  def test_other_tasks_run_while_the_model_answers
    ticks = 0
    reply = nil
    Task.new do
      while reply.nil?
        ticks += 1
        sleep_ms 5
      end
    end
    talk = Task.new { reply = FoundationModel::Session.new.respond("wait done") }
    talk.join
    assert_equal("done", talk.value)
    assert_equal(:DORMANT, talk.status)
    assert_true(ticks > 2)
  end

  def test_a_session_answers_one_call_at_a_time
    session = FoundationModel::Session.new
    replies = []
    tasks = %w[first second].map { |word| Task.new { replies << session.respond("wait #{word}") } }
    tasks.each { |task| task.join }
    assert_equal(%w[first second], replies)
  end

  def test_a_session_is_freed_with_its_object
    100.times { FoundationModel::Session.new }
    GC.start
    assert_true(FoundationModel::Session.new.respond("live").to_i < 50)
  end

  def test_a_session_that_was_not_opened_is_refused
    session = FoundationModel::Session.allocate
    assert_raise(TypeError) { session._poll }
  end
end
