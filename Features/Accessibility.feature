@smoke @accessibility
Feature: Accessibility
  The screens a participant sees work with VoiceOver, larger text and enough
  contrast: Xcode's accessibility audit finds no issue on them.

  The settings are not audited. They are a plain form of system switches, and
  the audit says of some switch labels and of the system's Done button that
  their text size cannot be changed, while the pictures of that screen at the
  largest text size show every label growing and wrapping.

  Scenario: The start, info, instructions, sheet and result screens pass the audit
    Given the app runs short sessions in English
    Then the screen passes the accessibility audit
    When I open the info page
    Then the screen passes the accessibility audit
    When I scroll to the end of the info page
    Then the screen passes the accessibility audit
    When I go back
    And I open the settings
    And I turn on research mode
    And I choose to answer by touching each circle
    And I let the participant see the result
    And I close the settings
    And I start the test
    Then the screen passes the accessibility audit
    When I begin the sheet
    Then the screen passes the accessibility audit
    When I complete the sheet by touching from circle 1
    And I complete every sheet by touching
    Then the screen passes the accessibility audit
