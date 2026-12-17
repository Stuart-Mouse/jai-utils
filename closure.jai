/*
    closure.jai         written by u0
    
    This is a *somewhat* basic implementation of closures in Jai.
    There's probably more simple solutions one could come up with, but I wanted to make sure the user interface was simple enought that someone might actually consider using the module for real.
    If the feature can be implemented, but the user interface is terrible, no one will want to use it!
    To that end, I think the interface here mostly accomplishes the goal.  
    Making and calling closures is pretty simple, and the additional compilation errors should do well enough to prevent confusion on the part of the user.
    
    One of the remaining problems that would inhibit the usability of closures in Jai is that we can't overload the procedure call operator `()`.
    This means that the caller can't just treat a closure like a regular procedure, and they need to invoke a special macro in order to actually call the closure.
    So if one wanted to write some code in which a user could pass either a regular procedure or a closure as a callback, they would need to do some extra work to handle each case separately, due to the syntactic difference.
    
    It's also a little bit annoying to manually write out closure types. 
    Type inference and type_of() help out in a lot of cases, but there are still cases (such in return values) that you will need to write out the Closure type signature manually, and it's a bit gross.
    
    
    On memory managment:
    
    Unlike many other languages with relatively high-level features like closures, 
    Jai does not have any kind of automatic memory management mechanism that we can directly leverage to handle the allocation and deallocation of our closure captures.
    The user needs to take responsibility for their own memory management here, though I have tried to make that as simple as possible.
    
    When a Closure is created, all of its essential data (including the captures) are bundled as a single allocation.
    That means that when you are done with a closure, it's just a single call to free() to clean up.
    If you are only passing a closure down the call stack, then proper memory management is as simple as a single defer.
    
    If however, you are capturing things by pointer and storing closures for longer than the duration of the maker's scope, you have a little bit more to consider.
    In this module, all captures are only shallowly copied. That means that if you capture a pointer to something (or some struct which contains pointers), we don't automatically deep copy through those pointers and add those to the closure allocation.
    In theory you could do this manually, but at the moment there's no mechanism in place that would allow you to link the deinitialization that the caller needs to perform to the freeing of the closure.
    
    I am somewhat considering adding some kind of mechanism to allow a user to pass a deinit callback that will be run when the closure is destroyed, but that would add a little bit to the allocation overhead.
    This could be used to make it easier to the maker of a closure to pass more dynamically-allocated data when needed, but also maybe this just assumes or encourages a form of memory management that is not ideal anyways.
    I dunno.  If you have thoughts on this matter, let me know what you think.
    
    
    Other things:
    
    If you forget the second pair of `()` on a closure call, you will get a not-so-helpful compiler error stating that `Macros are not legal as runtime expressions.` 
    This is due to the fact that you are simply returning a macro from call() and not invoking it, so the macro itself is treated as a runtime value.
    
    Another thing worth noting is that default argument values do not work when calling a closure, since default argument values are not proper to a procedure Type, but to a particular procedure.
    It's not impossible that such a feature could be implemented, but it would require either that every single closure would become a unique type (which is very undesirable), or it would require a substantial chunk of additional overhead to accomplish through runtime reflection.
    
    Also, be warned that attempting to print the type of a Closure will crash your program.
    This is because the compiler does not store type info for polymorphic types into constant storage, 
    so printing the type of a struct which takes a polymorphic type as a parameter will result in a crash at runtime.
*/

// Set this to true and compile ths file to see the demo.
#if false {
    main :: () {
        log("\n===== Basics of Closures =====\n");
        {
            local := 5;
            
            // First, declare the capture procedure.
            // The only restriction placed on a capture procedure is that it must have a *$T as its first parameter, as this parameter will be used for passing the user captures.
            // Even if you don't actually pass any captures, you must still follow this convention. 
            // (Perhaps I will remove this restriction in the future, but I haven't gotten around to it yet.)
            closure_proc :: (using captures: *$Captures, parameter: int) -> int {
                return parameter + local;
            }
            
            // We then need to use code_of in order to get the procedure code, since this is the only way to ensure that we will actually get the procedure body inside of make_closure.
            // The captures are defined in an array or struct literal that is passed as Code for the second argument.
            my_closure := make_closure(code_of(closure_proc), [ local ]);
            
            result := call(my_closure)(3);
            log("result is %", result);
            
            free_closure(my_closure);
            
            // Uncomment the following line to see what happens if you try to call a closure after it has been freed.
            // call(my_closure)(3);
            
            // Note that the Closure type is parameterized on the base procedure type given, and not on the captures.
            // So even though closure_proc_2 ultimately takes a different type for Captures after we specialize it, 
            // that does not affect how we call the procedure, so it is considered the same Type.
            // Perhaps this is obvious to anyone who has used closures before, but I figured it was still worth noting.
            
            get_another_closure :: () -> type_of(my_closure) {
                // Note that we are capturing 'local' here by value, so when we can still validly return the closure 
                // and its captures will retain the values they had at the time of the call to make_closure().
                local: u32 = 20;
                
                closure_proc :: (using captures: *$Captures, parameter: int) -> int {
                    return parameter - local;
                }
                result := make_closure(code_of(closure_proc), [ local ]);
                
                // When we change local here, it will not affect that value captured above.
                local *= 10;
                
                return result;
            }
            
            my_closure = get_another_closure();
            
            result = call(my_closure)(3);
            log("result is %", result);
            
            free_closure(my_closure);
        }
        
        log("\n===== Capture by Pointer =====\n");
        {
            // You can also capture variables by pointer, like so.
            counter := 0;
            
            closure_proc :: (using captures: *$Captures, increment: int) {
                log("The value of counter is currently %. Incrementing by %...", counter.*, increment);
                counter.* += increment;
            }
            
            my_closure := make_closure(code_of(closure_proc), [ *counter ]);
            
            call(my_closure)(1);
            call(my_closure)(2);
            call(my_closure)(3);
            
            log("After all that, the value of counter is %", counter);
        }
        
        log("\n===== Capture Using a Struct Literal =====\n");
        {
            // A technical note...
            // The nice capture syntax here is accomplished using a little metaprogramming trick that I discovered a while back.
            // Basically, the way Jai typechecks Code, there are a few kinds of expressions that we can actually pass as untyped Code in a procedure call.
            // Both struct and array literals work this way, and we can leverage this to pass more structured Code nodes to a macro in a way that is highly ergonomic for the caller.
            // The macro implementor also gets some nice gurantees about the structure of the incoming code for free, which is also a plus.
            
            // As a user...
            // When passing an array literal for our capture expression, you are restricted to passing only simple identifiers, or pointers to identifiers.
            // This is probably plenty fine in most cases, and I figure it will be the most common way for people to pass captures.
            // But, if you need something a bit more flexible or if you simply want to rename a particular local variable as you capture it, you can use a struct literal.
            // Since we derive the capture name from the 'member' name in the struct literal, the right-hand side of the assignment is permitted to be any arbitrarily complex expression.
            
            counter := 0;
            
            closure_proc :: (using captures: *$Captures, increment: int) {
                log("The value of counter is currently %. Incrementing by min(%, %)...", counter_pointer.*, increment, max_increment);
                counter_pointer.* += min(increment, max_increment);
            }
            
            // We want to be more explicit that we are passing counter by pointer, and we want to pass the value of max_increment inline.
            my_closure := make_closure(code_of(closure_proc), { counter_pointer = *counter, max_increment = (3 - 1) * (5 - 2) });
            
            call(my_closure)(1);
            call(my_closure)(5);
            call(my_closure)(10);
            
            log("After all that, the value of counter is %", counter);
        }
        
        log("\n===== Closure Introspection =====\n");
        {
            // Because we store the type info for a closure and its captures in Closure_Data, you can directly inspect the contents of a closure's captures at runtime.
            // This may come in handy for debugging, or could be used treated as an additional feature, allowing one to modify the a closure's captures before a call.
            
            get_a_closure :: () -> *Closure(#type (*$T)) {
                captured_int    := 1;
                captured_float  := 2.0;
                captured_string := "three";
                
                closure_proc :: (using captures: *$Captures) {
                    log("captured_int is %", captured_int);
                    log("captured_float is %", captured_float);
                    log("captured_string is %", captured_string);
                }
                
                return make_closure(code_of(closure_proc), [ captured_int, captured_float, captured_string ]);
            }
            
            my_closure := get_a_closure();
            captures   := get_captures_as_any(my_closure);
            
            // Once you have the captures as an Any, you can just pass it to print to see what's in it.
            log("my_closure captured %", captures);
            
            // Or, you can use the type info to introspect and modify the capture's contents.
            // Here we just multiply any captured floats by two.
            capture_struct_info := cast(*Type_Info_Struct) captures.type;
            for capture_struct_info.members {
                if it.type == type_info(float) {
                    float_ptr := (captures.value_pointer + it.offset_in_bytes).(*float);
                    float_ptr.* *= 2;
                }
            }
            
            call(my_closure)();
            
            // NOTE: In the future, I will probably also experiment with adding dyncall-style functionality to closures, 
            //       so that one can call a closure without actually needing to know its type statically. 
            //       Obviously this will come with much more runtime overhead, but it will remain an entirely optional feature, so you don't pay for it if you don't use it.
            //       I have already implemented such a thing before, but it was a little half-baked, so it should be interesting to give it another go.
        }
    }
}



Closure_Data :: struct {
    closure_type_info:  *Type_Info; // Previously this contained more information, but now it is really only used for validation. Perhaps this should only be present in debug builds?
    capture_type_info:  *Type_Info;
    proc:               *void;
    captures:           void;       // We allocate the Closure_Data and capture struct together, so the address of this member will be the start of the captures struct.
}

Closure :: struct(Base_Procedure_Type: Type) {
    using #as data: Closure_Data;
}

Dummy_Closure_Type :: Closure(#type (*$T));

// We zero-out the closure data before freeing it in order to help catch use-after-free errors and improperly initialized Closures.
free_closure :: (closure: *Closure_Data) {
    closure.* = {};
    free(closure);
}

get_captures_as_any :: (closure: *Closure_Data) -> Any {
    return Any.{ closure.capture_type_info, *closure.captures };
}


make_closure :: ($procedure: Code, $captures: Code, $loc := #caller_location) -> *$R #modify {
    // We do minimal validation here because we will need to do a bunch in the body anyhow.
    // But we do need to at least get the procedure type here and us it to generate the Closure return type.
    // Forunately for us, it seems that the polymorphic type of procedure, which is something like ($, ...) -> (...)
    // will compare equal with other polymorphic procedures using the same form, which means we don't need to use 
    // a double dynamic_specialize in order to create the type-erased version of the procedure type (where the first parameter type is rectified to *void)
    
    status, root_type := get_root_type(procedure);
    if status != .SUCCESS {
        // TODO: This should really be a compiler_report and assert false kind of situation...
        compiler_report("Unable to infer the type of 'procedure' from the given code. Parameter 'procedure' must be the code_of() of a polymorphic procedure whose first parameter is a *$T.", loc);
        return false;
    }
    
    error_message := "Parameter 'procedure' must be a polymorphic procedure whose first parameter is a *$T when captures are used. This first parameter is used to pass the closure's capture struct.";
    
    proc_info := root_type.(*Type_Info_Procedure);
    if proc_info.type != .PROCEDURE {
        // error_message := "Parameter 'procedure' must be code_of(P), where P is a procedure identifier.";
        compiler_report(error_message, loc);
        return false;
    }
    
    // if captures != #code,null {
    //     error_message := "Parameter 'procedure' must be a polymorphic procedure whose first parameter is a *$T when captures are used. This first parameter is used to pass the closure's capture struct.";
        if proc_info.argument_types.count < 1 { 
            compiler_report(error_message, loc);
            return false;
        }
        
        pointer_type := proc_info.argument_types[0].(*Type_Info_Pointer);
        if pointer_type.type            != .POINTER 
        || pointer_type.pointer_to.type != .POLYMORPHIC_VARIABLE {
            compiler_report(error_message, loc);
            return false;
        }
    // }
    
    R = #dynamic_specialize Closure(Base_Procedure_Type = root_type);
    return true;
} #expand {
    closure: *R;
    
    insert_scope :: #scope_make(#scope_parent(captures));
    #scope_bind(insert_scope)(R, closure);
    
    #insert,scope(insert_scope) -> Code {
        ok, capture_args := process_capture_literal(captures);
        if !ok  return #code,null;
        
        capture_types_decl := ifx 1 {
            expressions := NewArray(capture_args.count, *Code_Node);
            for arg, index: capture_args {
                expressions[index] = make_type_of(arg.expression);
            }
            array_literal := make_array_literal(make_type_inst_from_ident("Type"), expressions);
            make_constant_declaration("CAPTURE_TYPES",  array_literal);
        };
        
        capture_struct_decl := ifx 1 { 
            block := make_empty_block(capture_args.count);
            
            for arg, index: capture_args {
                type_index  := make_binary_operator(.ARRAY_SUBSCRIPT, make_ident("CAPTURE_TYPES"), make_integer_literal(index));
                type_inst   := make_type_inst(type_index);
                
                declaration := make_declaration(arg.name.name, type_inst);
                block.statements[index] = declaration;
            }
            
            code_struct := New(Code_Struct);
            link_struct_body(code_struct, block);
            
            make_constant_declaration("Capture", code_struct);
        };
        
        // Because we can't use bake_arguments to specialize the procedure automatically, we just do it here manually by replacing the first parameter type with the defined captures type.
        specialized_proc_decl := ifx 1 {
            // NOTE: We already validated the header enough in the omdify to know the cast and array access below are valid.
            header := compiler_get_nodes(procedure).(*Code_Procedure_Header);
            header.arguments[0].type_inst = make_type_inst_from_ident("Capture");
            make_constant_declaration("specialized_proc", header);
        }
        
        return_block := ifx 1 {
            prefix\_statements_count := 5;
            
            block := make_empty_block(prefix_statements_count + capture_args.count);
            prefix_statements       := array_view(block.statements, 0, prefix_statements_count);
            capture_init_statements := array_view(block.statements, prefix_statements_count, capture_args.count);
            
            // I would like to move most of these statements out of the #insert entirely, but we can't really do so because we need the declaration of Capture to be visible.
            prefix_statements[0] = compiler_get_nodes(#code closure = alloc(size_of(Closure_Data) + size_of(Capture)));
            prefix_statements[1] = compiler_get_nodes(#code closure.closure_type_info = type_info(R));
            prefix_statements[2] = compiler_get_nodes(#code closure.capture_type_info = type_info(Capture));
            prefix_statements[3] = compiler_get_nodes(#code closure.proc = xx specialized_proc);
            prefix_statements[4] = compiler_get_nodes(#code captures := cast(*Capture) *closure.captures);
            
            captures_ident := make_ident("captures");
            for arg, index: capture_args {
                assignment := make_binary_operator(#char "=",
                    left  = make_binary_operator(#char ".", captures_ident, arg.name),
                    right = arg.expression,
                );
                capture_init_statements[index] = assignment;
            }
            
            block;
        };
        
        block := make_block([
            capture_types_decl, 
            capture_struct_decl, 
            specialized_proc_decl,
            return_block,
        ]);
        
        // print_code(block);
        return compiler_get_code(block);
    }
    
    return closure;
}


call :: ($closure: Code, $Caller_Type := void) -> $R #modify {
    if Caller_Type.(*Type_Info).type != .VOID {
        compiler_report("Do not pass Caller_Type explicitly to 'call'. This argument is filled in automatically by the macro's #modify.");
        return false;
    }
    
    status, root_type := get_root_type(closure);
    if status != .SUCCESS {
        return false, "Unable to get root type of parameter 'closure'.";
    }
    
    pointer_info := root_type.(*Type_Info_Pointer);
    if pointer_info.type != .POINTER {
        return false, "Parameter 'closure' must be a *Closure.";
    }
    struct_info := pointer_info.pointer_to.(*Type_Info_Struct);
    if struct_info.type != .STRUCT 
    || struct_info.polymorph_source_struct != type_info(Dummy_Closure_Type).polymorph_source_struct {
        return false, "Parameter 'closure' must be a *Closure.";
    }
    
    Caller_Type = #dynamic_specialize Closure_Caller(Closure_Type = get_type(struct_info));
    caller_info := Caller_Type.(*Type_Info_Struct);
    
    // NOTE: This relies on Call_Macro_Type_After_Bake being the first member of Caller_Type.
    R = (caller_info.constant_storage.data + caller_info.members[0].offset_into_constant_storage).(*Type).*;
    return true;
} #expand {
    return,macro_constant #bake_arguments Caller_Type.__call_macro__(closure_expression = closure);
}

#scope_module

// Maybe one could argue that this is more added complexity than it's really worth, but it does make the syntax for calling a closure considerably nicer.
// The basic idea here is very similar to the decompose macro from tuple.jai, where we return a macro from another macro to handle the variation in argument / return value counts across different Closure types.
Closure_Caller :: struct(Closure_Type: Type) {
    // NOTE: Call_Macro_Type_After_Bake must remain the first member here so that we access it validly in the #modify for `call`.
    Call_Macro_Type_After_Bake :: type_of(#bake_arguments __call_macro__(closure_expression = Closure_Type.{}));
    
    ARGUMENT_TYPES :: #run -> [] Type {
        proc_info := type_info(Closure_Type.Base_Procedure_Type);
        types := NewArray(proc_info.argument_types.count, Type,, temp);
        for proc_info.argument_types {
            types[it_index] = get_type(it);
        }
        types[0] = *void;
        return types;
    }
    
    RETURN_TYPES :: #run -> [] Type {
        proc_info := type_info(Closure_Type.Base_Procedure_Type);
        types := NewArray(proc_info.return_types.count, Type,, temp);
        for proc_info.return_types {
            types[it_index] = get_type(it);
        }
        return types;
    }
    
    Generic_Procedure_Type :: #insert -> Code {
        arguments := NewArray(ARGUMENT_TYPES.count, *Code_Declaration);
        argument_types_array_ident := make_ident("ARGUMENT_TYPES");
        for 0..ARGUMENT_TYPES.count-1 {
            arguments[it] = make_declaration("",
                make_type_inst(make_array_subscript(argument_types_array_ident, it), flags = .TYPE_DIRECTIVE)
            );
        }
        
        returns := NewArray(RETURN_TYPES.count, *Code_Declaration);
        return_types_array_ident := make_ident("RETURN_TYPES");
        for 0..RETURN_TYPES.count-1 {
            returns[it] = make_declaration("",
                make_type_inst(make_array_subscript(return_types_array_ident, it), flags = .TYPE_DIRECTIVE)
            );
        }
        
        proc_header := make_procedure_header({ arguments = arguments, returns = returns, procedure_flags = .TYPE_ONLY });
        type_inst   := make_type_inst_from_procedure_header(proc_header);
        
        return compiler_get_code(type_inst);
    };
    
    /*
        The macro generated here just wraps the actuall closure procedure call and marshals the arguments/returns accordingly.
        The main reason this is necessary is just to encode the cast to the correct Generic_Procedure_Type, since this is type information that we only have access to through the Closure type.
        Because we don't want to make the user pass the closure explicitly to both macros, we take the closure expression as Code in the main `call` macro, and then bake it before returning the resulting macro to the user.
        
        __call_macro__ :: ($closure_expression: Code, a0: ARGUMENT_TYPES[0], a1: ARGUMENT_TYPES[1], ...) -> r0: RETURN_TYPES[0], r1: RETURN_TYPES[1], ... {
            closure := #insert closure_expression;
            assert(closure.closure_type_info == type_info(Closure_Type)); // Additional safety check to make sure closure is valid. Should we include this?
            proc := closure.proc.(Generic_Procedure_Type);
            r0, r1, ... := proc(*closure.captures, a0, a1, ...);
            return r0, r1, ...;
        }
    */
    __call_macro__ :: #insert -> Code {
        push_allocator(temp);
        auto_release_temp();
        
        proc_info := type_info(Closure_Type.Base_Procedure_Type);
        
        proc_header_info: Code_Procedure_Header;
        proc_header_info.procedure_flags = .MACRO;
        array_resize(*proc_header_info.arguments, proc_info.argument_types.count);
        array_resize(*proc_header_info.returns,   proc_info.return_types.count);
        
        // TODO: Need to replace first argument type with Closure type. 
        argument_types_array_ident := make_ident("ARGUMENT_TYPES");
        proc_header_info.arguments[0] = make_declaration("closure_expression", make_type_inst_from_ident("Code"), flags = .AUTO_VALUE_BAKE_IS_REQUIRED);
        for index: 1..proc_info.argument_types.count-1 {
            proc_header_info.arguments[index] = make_declaration(
                name        = tprint("a%", index), 
                type_inst   = make_type_inst(make_array_subscript(argument_types_array_ident, index)),
            );
        }
        
        return_types_array_ident := make_ident("RETURN_TYPES");
        for index: 0..proc_info.return_types.count-1 {
            proc_header_info.returns[index] = make_declaration(
                name        = tprint("r%", index), 
                type_inst   = make_type_inst(make_array_subscript(return_types_array_ident, index)),
            );
        }
        
        closure_ident := make_ident("closure");
        closure_decl  := compiler_get_nodes(#code closure := #insert closure_expression);
        type_check    := compiler_get_nodes(#code assert(closure.closure_type_info == type_info(Closure_Type), "Attempt to call a closure in which closure_type_info did not match the expected value. This is likely a use-after-free."));
        
        // proc := closure.proc.(Generic_Procedure_Type);
        inner_proc_decl := make_declaration("proc", 
            expression = make_cast(
                make_type_inst_from_ident("Generic_Procedure_Type"), 
                make_dot_dereference(closure_ident, "proc")
            )
        );
        
        proc_call: *Code_Node = ifx 1 {
            arguments := NewArray(proc_info.argument_types.count, Code_Argument);
            
            captures_expr := make_pointer_to(make_dot_dereference(closure_ident, "captures"));
            arguments[0] = { captures_expr, null };
            
            for index: 1..proc_info.argument_types.count-1 {
                arguments[index] = { expression = make_ident(tprint("a%", index)) };
            }
            
            make_procedure_call("proc", ..arguments);
        }
        
        if proc_info.return_types.count != 0 {
            assignment_arguments := NewArray(proc_info.return_types.count, Code_Comma_Separated_Argument);
            for index: 0..proc_info.return_types.count-1 {
                assignment_arguments[index] = { node = make_ident(tprint("r%", index)) };
            }
            proc_call = make_compound_declaration(assignment_arguments, expression = proc_call);
        }
        
        return_statement := ifx 1 {
            arguments := NewArray(proc_info.return_types.count, Code_Argument);
            for 0..proc_info.return_types.count-1 {
                arguments[it] = { expression = make_ident(tprint("r%", it)) };
            }
            make_return(..arguments);
        };
        
        body_block  := make_block([closure_decl, type_check, inner_proc_decl, proc_call, return_statement]);
        proc_header := make_procedure_header(proc_header_info, block = body_block);
        
        // print_code(proc_header);
        return compiler_get_code(proc_header);
    };
}



process_capture_literal :: (captures: Code) -> bool, [] Code_Argument #compile_time {
    capture_literal := compiler_get_nodes(captures).(*Code_Literal);
    if capture_literal.kind != .LITERAL {
        compiler_report("Parameter 'captures' must be an array or struct literal.", loc = get_location(capture_literal));
        return false, [];
    }
    
    capture_expressions: [] *Code_Node;
    if capture_literal.value_type == {
      case .STRUCT;
        literal_info := capture_literal.struct_literal_info;
        if literal_info.type_expression != null {
            compiler_report("Capture struct literal should not be explicitly typed.", loc = get_location(capture_literal));
            return false, [];
        }
        capture_expressions = literal_info.arguments;
        
      case .ARRAY;
        literal_info := capture_literal.array_literal_info;
        if !(literal_info.array_literal_flags & .WAS_UNTYPED) {
            compiler_report("Capture array literal should not be explicitly typed.", loc = get_location(capture_literal));
            return false, [];
        }
        capture_expressions = literal_info.array_members;
        
      case;
        compiler_report("Parameter 'captures' must be an array or struct literal.", loc = get_location(capture_literal));
        return false, [];
    }
    
    // The same logic is used to process the capture expressions, whether an array or struct literal was provided.
    capture_args := NewArray(capture_expressions.count, Code_Argument);
    for capture_expression, index: capture_expressions {
        arg := *capture_args[index];
        error_expression: *Code_Node;
        
        if capture_expression.kind == {
          case;
            error_expression = capture_expression;
            
          case .IDENT;
            arg.name       = xx capture_expression;
            arg.expression = arg.name;
            
          case .UNARY_OPERATOR;
            unary_op := capture_expression.(*Code_Unary_Operator);
            if unary_op.subexpression.kind == .IDENT && unary_op.operator_type == #char "*" {
                arg.name       = xx unary_op.subexpression;
                arg.expression = unary_op;
            } else {
                error_expression = unary_op;
            }
            
          case .BINARY_OPERATOR;
            binary_op := capture_expression.(*Code_Binary_Operator);
            if binary_op.operator_type == #char "=" {
                assert(binary_op.left.kind == .IDENT);
                arg.name       = xx binary_op.left;
                arg.expression = binary_op.right;
            }
        }
        
        if error_expression {
            compiler_report("Invalid capture expression: must be an identifier or pointer to identifier.", loc = get_location(error_expression));
            return false, [];
        }
        assert(arg.expression != null);
    }
    
    // Verify that there are no name conflicts in the provided captures.
    for arg, index: capture_args {
        for other_index: 0..index-1 {
            other := capture_args[other_index];
            if arg.name.name == other.name.name {
                error_message := tprint("Name conflict in parallel_for captures: '%'", arg.name);
                compiler_report(error_message, loc = get_location(arg.name));
            }
        }
    }
    
    return true, capture_args;
}



#import "Basic";
#import "Compiler";

// This has some stuff in it that is pretty indispensible to the code generation we are doing here.
#import,file "compiler_utils.jai";

