defmodule KeyHandlerTest do
  use ExUnit.Case

  test "create Alice and Bob's keys that match" do
    alice_key = KeyHandler.new()
    %{prime: prime, generator: generator} = alice_key.generator
    bob_key = KeyHandler.new(prime, generator)

    assert alice_key.generator == bob_key.generator
    assert alice_key.public != bob_key.public
    assert alice_key.private != bob_key.private
  end
end
