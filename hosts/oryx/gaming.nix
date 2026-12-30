{
  lib,
  ...
}:

{
  # Intel thermal management for sustained gaming workloads.
  services.thermald.enable = lib.mkForce true;

  # Provide additional shader-cache headroom for repeated game launches.
  environment.sessionVariables = {
    __GL_SHADER_DISK_CACHE_SIZE = "10737418240";
  };
}
