extends RefCounted

## 小屋内的视线。角色眼睛略向前，墙、关着的窗、柜子、桌板和其他人都会挡住射线。
const RANGE := 7.5
const COS_HALF := 0.5
const MASK := 1|2|4


static func sees(actor: CharacterBody3D, eye: Vector3, forward: Vector3, target: Vector3, subject: CollisionObject3D = null) -> bool:
	var offset := target-eye
	var dist := offset.length()
	if dist<0.01 or dist>RANGE or forward.normalized().dot(offset/dist)<COS_HALF:
		return false
	var query := PhysicsRayQueryParameters3D.create(eye,target,MASK,[actor.get_rid()])
	var hit := actor.get_world_3d().direct_space_state.intersect_ray(query)
	return hit.is_empty() or (subject!=null and hit.collider==subject)
