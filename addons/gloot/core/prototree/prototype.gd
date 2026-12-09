class_name Prototype
extends RefCounted
## An item prototype.
##
## An item prototype contains a set of properties and is identified with an ID string. It can also contain other "child"
## prototypes as part of a prototype tree (prototree).

const _KEY_PROPERTIES = "properties"
const _KEY_PROTOTYPES = "prototypes"

var _id: String
var _properties: Dictionary
var _parent_ref: WeakRef = null
var _prototypes: Dictionary
var _all_prototypes: Dictionary
var _root_ref: WeakRef = null


func _init(id: String) -> void:
    _id = id


func _get_parent() -> Prototype:
    return (_parent_ref.get_ref() as Prototype) if _parent_ref != null else null


func _get_root() -> Prototype:
    return (_root_ref.get_ref() as Prototype) if _root_ref != null else null


## Returns the prototype ID string.
func get_id() -> String:
    return _id


## Checks if the prototype inherits the prototype with the given ID.
func inherits(prototype_id: String) -> bool:
    assert(_prototype_id_taken(prototype_id), "Prototype '%s' not found!" % prototype_id)

    var x = self
    while x:
        if x._id == prototype_id:
            return true
        x = x._get_parent()
    return false


func _defines_or_overrides_property(property: String) -> bool:
    return _properties.has(property)


## Checks if the prototype inherits the given property.
func inherits_property(property: String) -> bool:
    var p := _get_parent()
    if is_instance_valid(p):
        return p.has_property(property)
    return false


## Checks if the prototype defines the given property.
func defines_property(property: String) -> bool:
    return _defines_or_overrides_property(property) && !inherits_property(property)


## Checks if the prototype overrides the given property.
func overrides_property(property: String) -> bool:
    return _defines_or_overrides_property(property) && inherits_property(property)


## Checks if the prototype has the given property (either by defining, inheriting or overriding it).
func has_property(property: String) -> bool:
    if _defines_or_overrides_property(property):
        return true
    var p := _get_parent()
    if is_instance_valid(p):
        return p.has_property(property)
    return false


## Returns the value of the given property. If the prototype does not have the property, `default_value` is returned.
func get_property(property: String, default_value: Variant = null) -> Variant:
    if _properties.has(property):
        return _properties[property]
    var p := _get_parent()
    if is_instance_valid(p):
        return p.get_property(property, default_value)
    return default_value


## Returns a `Dictionary` of all prototype properties (defined, inherited or overridden).
func get_properties() -> Dictionary:
    var result := _properties.duplicate()
    var p := _get_parent()
    if !is_instance_valid(p):
        return result

    result.merge(p.get_properties())
    return result


## Sets the given property for the prototype.
func set_property(property: String, value: Variant) -> void:
    if get_property(property) == value:
        return
    _properties[property] = value


## Checks if the prototype contains the prototype with the given ID within the prototype tree.
func is_inherited_by(prototype_id: String) -> bool:
    return _find_derived_prototype(prototype_id) != null


## Creates a child prototype with the given ID that inherits the prototype.
func inherit(prototype_id: String) -> Prototype:
    # TODO: Consider using a prototype as input
    assert(!_prototype_id_taken(prototype_id), "Prototype '%s' already defined!" % prototype_id)
    var new_prototype := Prototype.new(prototype_id)
    new_prototype._parent_ref = weakref(self)
    var r := _get_root()
    if r != null:
        new_prototype._root_ref = weakref(r)
    else:
        new_prototype._root_ref = weakref(self)

    _prototypes[prototype_id] = new_prototype
    var child_root := new_prototype._get_root()
    if child_root != null:
        child_root._all_prototypes[prototype_id] = new_prototype

    return new_prototype


## Returns the derived prototype with the given ID.
func get_derived_prototype(prototype_id: String) -> Prototype:
    assert(!prototype_id.is_empty(), "Invalid prototype ID (empty string)!")
    var result := _find_derived_prototype(prototype_id)
    assert(result != null, "Derived prototype not found: '%s'" % prototype_id)
    return result


func _find_derived_prototype(prototype_id: String) -> Prototype:
    if !_prototype_id_taken(prototype_id):
        return null
    if _prototypes.has(prototype_id):
        return _prototypes[prototype_id]
    for p in _prototypes:
        var prototype: Prototype = _prototypes[p]._find_derived_prototype(prototype_id)
        if is_instance_valid(prototype):
            return prototype
    return null


## Returns the ID of the prototype.
func get_prototype_id() -> String:
    return _id


func _is_root() -> bool:
    return !is_instance_valid(_get_parent())


## Returns an array of all derived prototypes.
func get_derived_prototypes() -> Array:
    return _prototypes.values().duplicate()


func _prototype_id_taken(prototype_id: String) -> bool:
    var r := _get_root()
    if r != null:
        if prototype_id == r._id:
            return true
        return r._all_prototypes.has(prototype_id)
    else:
        return _all_prototypes.has(prototype_id)


func _clear() -> void:
    _properties.clear()
    _prototypes.clear()
    _all_prototypes.clear()
