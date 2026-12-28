*&---------------------------------------------------------------------*
*& Class ZCL_MM_BAPIRET2_INTERPRETER
*&---------------------------------------------------------------------*
*& Turns a BAPIRET2 return table into one verdict.
*&
*& The trap this class exists to close: BAPI_PO_CREATE1 does not
*& raise an exception when SAP rejects the document. It returns
*& normally, with the rejection sitting in the RETURN table as
*& type E or A. Code that checks sy-subrc after the call (it is
*& almost always 0) and commits anyway is the classic beginner
*& BAPI bug. The return table IS the result; this class reads it.
*&
*& Rules, fail-closed:
*&   E, A          -> error: do not commit, roll back.
*&   W             -> warning: document may be created, but the
*&                    caller must surface it, never swallow it.
*&   S, I          -> success / information.
*&   anything else -> error. An unknown message type is not
*&                    proof of success, so it blocks the commit
*&                    exactly like an E does.
*& Pure function over a table: no SAP call, fully unit-testable.
*&---------------------------------------------------------------------*
CLASS zcl_mm_bapiret2_interpreter DEFINITION
  PUBLIC
  FINAL
  CREATE PUBLIC.

  PUBLIC SECTION.
    TYPES: BEGIN OF ty_verdict,
             has_error           TYPE abap_bool,
             has_warning         TYPE abap_bool,
             error_count         TYPE i,
             warning_count       TYPE i,
             first_error_message TYPE string,
           END OF ty_verdict.

    METHODS interpret
      IMPORTING
        it_returns       TYPE zif_mm_po_bapi_gateway=>ty_returns
      RETURNING
        VALUE(rs_verdict) TYPE ty_verdict.

ENDCLASS.


CLASS zcl_mm_bapiret2_interpreter IMPLEMENTATION.

  METHOD interpret.
    LOOP AT it_returns INTO DATA(ls_return).
      CASE ls_return-msg_type.
        WHEN 'W'.
          rs_verdict-has_warning = abap_true.
          rs_verdict-warning_count = rs_verdict-warning_count + 1.
        WHEN 'S' OR 'I'.
          " Expected on success; carries no decision.
        WHEN OTHERS.
          " E, A and every unknown letter land here on purpose.
          rs_verdict-has_error = abap_true.
          rs_verdict-error_count = rs_verdict-error_count + 1.
          IF rs_verdict-first_error_message IS INITIAL.
            rs_verdict-first_error_message = ls_return-message.
          ENDIF.
      ENDCASE.
    ENDLOOP.
  ENDMETHOD.

ENDCLASS.
