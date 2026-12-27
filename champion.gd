extends CharacterBody2D


var movementSpeed: int = 200
var healthPoints: int = 500


func _ready():
    $HealthBar.MaxValue = healthPoints
    $HealthBar.Value = healthPoints

func _physics_process(delta: float) -> void:
    pass

#Move to X, Y
#Use Ability
#
