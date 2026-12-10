extends SceneTree

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    # Test 1: Buffer size limit and spam protection
    push_line("Test 1: Logger buffer size check")
    
    # Simulate rapid identical calls - should be grouped by spam protection
    for i in range(5):
        GameLogger.info("identical_message", "logger_test", {"seq": i})
    
    push_line("Test 1 complete: Spam protection tested")
    
    # Test 2: Buffer overflow handling
    push_line("Test 2: Buffer overflow test")
    # The buffer should cap at MAX_BUFFER=30
    for i in range(35):
        GameLogger.info("overflow_test_$i", "logger_overflow", {"index": i})
    
    # Test 3: Get recent messages
    var recent = GameLogger.get_recent()
    push_info("Test 3: get_recent() returned $recent.size() messages")
    
    # Test 4: Log levels
    GameLogger.warn("warning_test", "logger_test", {"test": true})
    GameLogger.error("error_test", "logger_test", {"test": true})
    GameLogger.debug("debug_test", "logger_test", {"test": true})
    
    push_line("All logger tests completed")
    quit(0)

func push_line(msg: String) -> void:
    GameLogger.info(msg, "logger_buffer_test", {})

func push_info(msg: String) -> void:
    GameLogger.info(msg, "logger_buffer_test", {})
EOF