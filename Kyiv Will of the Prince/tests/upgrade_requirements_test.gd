extends SceneTree

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    # Test upgrade requirements
    push_line("Test 1: Upgrade requirements test")
    
    var game := $../.. # Get parent game node
    if game == null:
        push_line("Could not find game node")
        quit(0)
    
    # Test upgrade requirements met
    var result := game.requirements_met("walls")
    push_line("Test 1a: requirements_met('walls') = $result")
    
    # Test upgrade requirements for unavailable upgrade
    var result2 := game.requirements_met("nonexistent_upgrade")
    push_line("Test 1b: requirements_met('nonexistent_upgrade') = $result2")
    
    # Test upgrade lock text
    var lock_text := game._upgrade_lock_text("walls")
    push_line("Test 1e: _upgrade_lock_text('walls') = $lock_text")
    
    # Test upgrade label
    var label := game._upgrade_label("walls")
    push_line("Test 1f: _upgrade_label('walls') = $label")
    
    # Test apply upgrade (may fail if not enough gold, but should not crash)
    var game_gd := $../..get_parent().get_parent()  # Get game.gd
    if game_gd != null and game_gd.has_method("apply_upgrade"):
        var apply_result := game_gd.apply_upgrade("walls")
        push_line("Test 1g: apply_upgrade('walls') result = $apply_result")
    
    push_line("Upgrade requirements test completed")
    quit(0)
EOF