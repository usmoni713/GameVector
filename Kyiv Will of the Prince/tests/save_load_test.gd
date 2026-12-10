extends SceneTree

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    # Test save/load cycle
    push_line("Test 1: Save/Load cycle test")
    
    var save_manager := SaveManagerScript.new()
    
    # Test saving
    var test_data := {"test_key": "test_value", "test_num": 123}
    var success := save_manager.save_game(1, test_data)
    push_line("Test 1a: Save slot 1 result: $success")
    
    # Test loading
    var loaded_data := save_manager.load_game(1)
    push_line("Test 1b: Loaded data: $loaded_data")
    
    if loaded_data.has("test_key") and loaded_data["test_key"] == "test_value":
        push_line("Test 1c: Data integrity - PASSED")
    else:
        push_line("Test 1c: Data integrity - FAILED")
    
    # Test delete
    var delete_success := save_manager.delete_game(1)
    push_line("Test 1d: Delete result: $delete_success")
    
    # Test slot summary
    var summary := save_manager.slot_summary(1)
    push_line("Test 1e: Slot summary: $summary")
    
    push_line("Save/Load test completed")
    quit(0)
EOF