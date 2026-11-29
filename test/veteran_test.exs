defmodule VeteranTest do
  use ExUnit.Case
  doctest Veteran

  test "greets the world" do
    assert Veteran.hello() == :world
  end
end
