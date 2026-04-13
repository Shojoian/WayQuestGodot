# Global.gd
extends Node

# We store the basis (orientation) instead of just degrees 
# to preserve the full 3D look/tilt
var saved_camera_basis: Basis = Basis.IDENTITY
var first_load: bool = true
