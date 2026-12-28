*&---------------------------------------------------------------------*
*& ABAP Unit tests for ZCL_MM_BAPIRET2_INTERPRETER.
*& Not executed in this environment (no SAP system) - see README.
*&---------------------------------------------------------------------*
CLASS ltcl_interpreter DEFINITION FINAL FOR TESTING
  DURATION SHORT
  RISK LEVEL HARMLESS.

  PRIVATE SECTION.
    METHODS empty_table_is_clean FOR TESTING.
    METHODS success_and_info_are_clean FOR TESTING.
    METHODS warning_does_not_block FOR TESTING.
    METHODS error_blocks FOR TESTING.
    METHODS abort_blocks FOR TESTING.
    METHODS unknown_type_fails_closed FOR TESTING.
    METHODS first_error_message_kept FOR TESTING.

    METHODS ret
      IMPORTING
        iv_type         TYPE c
        iv_message      TYPE string DEFAULT 'msg'
      RETURNING
        VALUE(rs_ret)   TYPE zif_mm_po_bapi_gateway=>ty_return.
ENDCLASS.


CLASS ltcl_interpreter IMPLEMENTATION.

  METHOD ret.
    rs_ret = VALUE #( msg_type = iv_type message = iv_message ).
  ENDMETHOD.

  METHOD empty_table_is_clean.
    DATA(ls) = NEW zcl_mm_bapiret2_interpreter( )->interpret(
      VALUE #( ) ).
    cl_abap_unit_assert=>assert_false( ls-has_error ).
    cl_abap_unit_assert=>assert_false( ls-has_warning ).
  ENDMETHOD.

  METHOD success_and_info_are_clean.
    DATA(ls) = NEW zcl_mm_bapiret2_interpreter( )->interpret(
      VALUE #( ( ret( 'S' ) ) ( ret( 'I' ) ) ) ).
    cl_abap_unit_assert=>assert_false( ls-has_error ).
    cl_abap_unit_assert=>assert_equals(
      act = ls-error_count exp = 0 ).
  ENDMETHOD.

  METHOD warning_does_not_block.
    DATA(ls) = NEW zcl_mm_bapiret2_interpreter( )->interpret(
      VALUE #( ( ret( 'W' ) ) ( ret( 'S' ) ) ) ).
    cl_abap_unit_assert=>assert_false( ls-has_error ).
    cl_abap_unit_assert=>assert_true( ls-has_warning ).
    cl_abap_unit_assert=>assert_equals(
      act = ls-warning_count exp = 1 ).
  ENDMETHOD.

  METHOD error_blocks.
    DATA(ls) = NEW zcl_mm_bapiret2_interpreter( )->interpret(
      VALUE #( ( ret( 'S' ) ) ( ret( 'E' ) ) ) ).
    cl_abap_unit_assert=>assert_true( ls-has_error ).
    cl_abap_unit_assert=>assert_equals(
      act = ls-error_count exp = 1 ).
  ENDMETHOD.

  METHOD abort_blocks.
    DATA(ls) = NEW zcl_mm_bapiret2_interpreter( )->interpret(
      VALUE #( ( ret( 'A' ) ) ) ).
    cl_abap_unit_assert=>assert_true( ls-has_error ).
  ENDMETHOD.

  METHOD unknown_type_fails_closed.
    " A letter nobody documented is not proof of success.
    DATA(ls) = NEW zcl_mm_bapiret2_interpreter( )->interpret(
      VALUE #( ( ret( 'X' ) ) ) ).
    cl_abap_unit_assert=>assert_true( ls-has_error ).
  ENDMETHOD.

  METHOD first_error_message_kept.
    DATA(ls) = NEW zcl_mm_bapiret2_interpreter( )->interpret(
      VALUE #( ( ret( iv_type = 'E' iv_message = 'first' ) )
               ( ret( iv_type = 'E' iv_message = 'second' ) ) ) ).
    cl_abap_unit_assert=>assert_equals(
      act = ls-first_error_message exp = 'first' ).
    cl_abap_unit_assert=>assert_equals(
      act = ls-error_count exp = 2 ).
  ENDMETHOD.

ENDCLASS.
